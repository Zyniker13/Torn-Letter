import Foundation
@preconcurrency import GameKit
import Observation
import SwiftUI
import TornLetterPlay

/// Playing with people elsewhere: signing in to Game Center, and keeping up with what comes from it.
@MainActor
@Observable
final class Online {
    #if os(macOS)
        typealias Screen = NSViewController
    #else
        typealias Screen = UIViewController
    #endif

    let desk: FarDesk
    /// Called when the player opens a letter from outside the app, such as from a notification.
    @ObservationIgnored var didChoose: (String) -> Void = { _ in }
    /// Game Center's own sign-in screen, kept until the player asks for it, so that nobody else is
    /// interrupted.
    private var signInScreen: Screen?
    /// Whether a parent or a manager has turned online play off.
    private(set) var isRestricted = false
    @ObservationIgnored private let gameCenter: GameCenterService?
    @ObservationIgnored private var isWatching = false

    var canSignIn: Bool { signInScreen != nil }

    init(launch options: LaunchOptions, outbox: [String: Data], keep: @escaping ([String: Data]) -> Void) {
        #if DEBUG
            if options.isFresh {
                gameCenter = nil
                let server = StandInServer()
                let account = server.account("Alice")
                account.isOpen = options.hasFarPlayers
                server.addAutomaticPlayer("Bob")
                server.addAutomaticPlayer("Carol")
                let desk = FarDesk(service: account)
                self.desk = desk
                account.didHear = { Task { await desk.refresh() } }
                return
            }
        #endif
        let service = GameCenterService()
        gameCenter = service
        desk = FarDesk(service: service, outbox: outbox, keep: keep)
    }

    /// Signs in, and then follows the player's matches for as long as the app is open, whichever
    /// windows come and go.
    func watch() {
        guard !isWatching else { return }
        isWatching = true
        guard let gameCenter else {
            Task { await desk.refresh() }
            return
        }
        #if os(macOS)
            guard Entitlement.isHeld("com.apple.developer.game-center") else { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] screen, _ in
            // GameKit calls this on the main thread.
            MainActor.assumeIsolated { self?.didAnswer(screen) }
        }
        Task {
            for await event in gameCenter.events() {
                await desk.refresh()
                if event.isChosen { didChoose(event.id) }
            }
        }
    }

    private func didAnswer(_ screen: Screen?) {
        signInScreen = screen
        isRestricted = GKLocalPlayer.local.isAuthenticated && GKLocalPlayer.local.isMultiplayerGamingRestricted
        Task { await desk.refresh() }
    }

    func signIn() {
        guard let signInScreen else { return }
        #if os(macOS)
            NSApplication.shared.keyWindow?.contentViewController?.presentAsSheet(signInScreen)
        #else
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            var top = scenes.compactMap(\.keyWindow).first?.rootViewController
            while let next = top?.presentedViewController { top = next }
            top?.present(signInScreen, animated: true)
        #endif
    }
}

/// Carries letters by Game Center's turn-based matches. Seats follow the order of the participants,
/// and whoever began the match is the first.
@MainActor
final class GameCenterService: MatchService {
    /// Something happened in a match. It is chosen when the player opened it from outside the app.
    struct Event: Sendable {
        let id: String
        let isChosen: Bool
    }

    struct Missing: Error {}

    private var known: [String: GKTurnBasedMatch] = [:]
    private var players: [String: GKPlayer] = [:]
    private let listener = Listener()

    var isOpen: Bool { GKLocalPlayer.local.isAuthenticated && !GKLocalPlayer.local.isMultiplayerGamingRestricted }

    func events() -> AsyncStream<Event> {
        let (stream, continuation) = AsyncStream<Event>.makeStream()
        listener.continuation = continuation
        GKLocalPlayer.local.register(listener)
        return stream
    }

    func friends() async -> [Friend] {
        // Game Center asks the player once whether the game may see their friends. A refusal lists
        // nobody.
        guard isOpen, let found = try? await GKLocalPlayer.local.loadFriends() else { return [] }
        for player in found { players[player.gamePlayerID] = player }
        return found.map { Friend(id: $0.gamePlayerID, name: $0.displayName) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func matches() async throws -> [FarMatch] {
        let found: [GKTurnBasedMatch]? = try await GKTurnBasedMatch.loadMatches()
        var matches: [FarMatch] = []
        for match in found ?? [] {
            if let one = try await read(match) { matches.append(one) }
        }
        return matches
    }

    func begin(people: Int, inviting friends: [Friend]) async throws -> FarMatch {
        let request = GKMatchRequest()
        request.minPlayers = people
        request.maxPlayers = people
        let invited = friends.compactMap { players[$0.id] }
        if !invited.isEmpty { request.recipients = invited }
        guard let match = try await read(GKTurnBasedMatch.find(for: request)) else { throw Missing() }
        return match
    }

    func save(_ id: String, data: Data) async throws {
        try await writable(id).saveCurrentTurn(withMatch: data)
    }

    func pass(_ id: String, data: Data, to seats: [Int]) async throws {
        let match = try await writable(id)
        try await match.endTurn(
            withNextParticipants: participants(seats, in: match), turnTimeout: FarDesk.patience, match: data)
    }

    func finish(_ id: String, data: Data, winner: Int?) async throws {
        let match = try await writable(id)
        // Someone who left keeps the outcome they left with, even when their stand-in wins.
        for (seat, participant) in match.participants.enumerated() where participant.matchOutcome == .none {
            participant.matchOutcome = winner.map { $0 == seat ? .won : .lost } ?? .tied
        }
        try await match.endMatchInTurn(withMatch: data)
    }

    func quit(_ id: String, handing turn: (data: Data, seats: [Int])?) async throws {
        guard let match = known[id] else { throw Missing() }
        if let turn {
            let match = try await writable(id)
            try await match.participantQuitInTurn(
                with: .quit, nextParticipants: participants(turn.seats, in: match), turnTimeout: FarDesk.patience,
                match: turn.data)
        } else if match.participants.first(where: isLocal)?.status == .invited {
            try await match.declineInvite()
        } else {
            try await match.participantQuitOutOfTurn(with: .quit)
        }
    }

    func remove(_ id: String) async throws {
        guard let match = known[id] else { throw Missing() }
        try await match.remove()
        known[id] = nil
    }

    // MARK: - Pieces

    /// The match, with any invitation accepted, because only someone who has joined may write to it.
    private func writable(_ id: String) async throws -> GKTurnBasedMatch {
        guard let match = known[id] else { throw Missing() }
        guard match.participants.first(where: isLocal)?.status == .invited else { return match }
        let joined: GKTurnBasedMatch? = try await match.acceptInvite()
        known[id] = joined ?? match
        return joined ?? match
    }

    private func participants(_ seats: [Int], in match: GKTurnBasedMatch) -> [GKTurnBasedParticipant] {
        seats.filter(match.participants.indices.contains).map { match.participants[$0] }
    }

    private func isLocal(_ participant: GKTurnBasedParticipant?) -> Bool {
        participant?.player?.gamePlayerID == GKLocalPlayer.local.gamePlayerID
    }

    private func hasLeft(_ participant: GKTurnBasedParticipant) -> Bool {
        participant.matchOutcome == .quit || participant.matchOutcome == .timeExpired
            || participant.status == .declined
    }

    /// Nil for a match that the player has given up.
    private func read(_ match: GKTurnBasedMatch) async throws -> FarMatch? {
        known[match.matchID] = match
        guard let seat = match.participants.firstIndex(where: { isLocal($0) }), !hasLeft(match.participants[seat])
        else { return nil }
        let data: Data? = try await match.loadMatchData()
        let isOver = match.status == .ended
        return FarMatch(
            id: match.matchID, seat: seat, names: match.participants.map { $0.player?.displayName },
            holdsTurn: !isOver && isLocal(match.currentParticipant), isOver: isOver,
            departed: Set(match.participants.indices.filter { hasLeft(match.participants[$0]) }), data: data ?? Data())
    }

    /// Hears from GameKit, which calls on the main thread.
    @MainActor
    private final class Listener: NSObject, GKLocalPlayerListener {
        var continuation: AsyncStream<Event>.Continuation?

        nonisolated func player(
            _ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool
        ) {
            let event = Event(id: match.matchID, isChosen: didBecomeActive)
            MainActor.assumeIsolated { _ = continuation?.yield(event) }
        }

        nonisolated func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
            let event = Event(id: match.matchID, isChosen: false)
            MainActor.assumeIsolated { _ = continuation?.yield(event) }
        }
    }
}
