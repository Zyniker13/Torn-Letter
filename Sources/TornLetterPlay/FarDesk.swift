import Foundation
import Observation
import TornLetterBots
import TornLetterCore

/// Someone who can be invited to a letter.
public struct Friend: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// One match, as the service that carries it sees it.
public struct FarMatch: Hashable, Identifiable, Sendable {
    public let id: String
    /// This player's seat.
    public var seat: Int
    /// The people's names by seat, where the service knows them.
    public var names: [String?]
    /// Whether this device may write to the match. Only one device may at a time.
    public var holdsTurn: Bool
    public var isOver: Bool
    /// People who gave up or declined.
    public var departed: Set<Int>
    /// The letter as last sent, or nothing before the first time.
    public var data: Data

    public init(
        id: String, seat: Int, names: [String?], holdsTurn: Bool, isOver: Bool = false, departed: Set<Int> = [],
        data: Data = Data()
    ) {
        self.id = id
        self.seat = seat
        self.names = names
        self.holdsTurn = holdsTurn
        self.isOver = isOver
        self.departed = departed
        self.data = data
    }
}

/// What carries letters between devices: Game Center in the app, and a stand-in in the tests.
@MainActor
public protocol MatchService: AnyObject {
    /// Whether the player is signed in and may play with others.
    var isOpen: Bool { get }
    func friends() async -> [Friend]
    func matches() async throws -> [FarMatch]
    /// Begins a match. Seats that no friend was invited to go to anyone who is looking for one, so
    /// it may turn out to be a match that someone else began.
    func begin(people: Int, inviting friends: [Friend]) async throws -> FarMatch
    /// Sends the letter and keeps the turn.
    func save(_ id: String, data: Data) async throws
    /// Sends the letter and hands the turn to the first of `seats`. If they run out of time it goes
    /// to the next.
    func pass(_ id: String, data: Data, to seats: [Int]) async throws
    /// Sends the letter for the last time and ends the match. No winner means nobody solved it.
    func finish(_ id: String, data: Data, winner: Int?) async throws
    /// Gives the match up. A device that holds the turn hands it on, with the letter.
    func quit(_ id: String, handing turn: (data: Data, seats: [Int])?) async throws
    /// Takes a match that is over off the player's list.
    func remove(_ id: String) async throws
}

/// Keeps this player's far letters in step with the match service. A move is kept on this device
/// first and sent after, so nothing is lost without a connection.
@MainActor
@Observable
public final class FarDesk {
    /// How a letter stands, for the list on the menu.
    public enum State: Hashable, Sendable {
        case yours
        /// Waiting for this person, or for someone to join.
        case waiting(for: String?)
        /// It is the player's turn, but the service hasn't handed it over yet.
        case arriving
        /// Moved here, and not yet sent.
        case unsent
        case solved(by: String, isPlayer: Bool)
        /// Over without being solved, because everyone else left.
        case abandoned
        case tooNew
        case unreadable
    }

    public struct Row: Hashable, Identifiable, Sendable {
        public let id: String
        /// Everyone at the table but the player.
        public let others: [String]
        public let state: State
        public let canOpen: Bool
        public let isOver: Bool
    }

    /// How long a person has for each move. The service hands the turn on after this.
    public static let patience: TimeInterval = 7 * 24 * 3_600
    /// A device that is handed someone else's turn takes them for gone only after most of that time
    /// has passed. Sooner than that, the service is only a moment behind.
    static let certainty: TimeInterval = 6 * 24 * 3_600

    public private(set) var isOpen = false
    public private(set) var friends: [Friend] = []
    /// True when the service last failed to answer.
    public private(set) var isInTrouble = false
    /// True while a new letter is being arranged.
    public private(set) var isBeginning = false

    /// Called when something new has happened in a letter.
    @ObservationIgnored public var didChange: (String) -> Void = { _ in }

    private var matches: [FarMatch] = []
    /// The newest copy of each letter, which may be ahead of the service.
    private var letters: [String: FarLetter] = [:]
    private var problems: [String: FarLetter.Problem] = [:]
    /// Each letter as the service last had it.
    @ObservationIgnored private var remote: [String: FarLetter] = [:]
    /// Letters moved in here and not yet sent, kept between launches.
    private var outbox: [String: Data] { didSet { if outbox != oldValue { keep(outbox) } } }
    @ObservationIgnored private let keep: ([String: Data]) -> Void
    @ObservationIgnored private let service: any MatchService
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var isWorking = false
    @ObservationIgnored private var hasMoreWork = false

    public init(
        service: any MatchService, outbox: [String: Data] = [:], now: @escaping () -> Date = { Date() },
        keep: @escaping ([String: Data]) -> Void = { _ in }
    ) {
        self.service = service
        self.outbox = outbox
        self.now = now
        self.keep = keep
    }

    // MARK: - What the Screen Shows

    /// The player's letters, with the ones that want a move first and the finished ones last.
    public var rows: [Row] {
        let rows = matches.map(row)
        return rows.filter { $0.state == .yours } + rows.filter { $0.state != .yours && !$0.isOver }
            + rows.filter(\.isOver)
    }

    public var turnsWaiting: Int { rows.count { $0.state == .yours } }

    public func letter(_ id: String) -> FarLetter? { letters[id] }

    public func seat(in id: String) -> Int? { match(id)?.seat }

    public func names(in id: String) -> [String?] { match(id)?.names ?? [] }

    public func state(of id: String) -> State? { match(id).map { state($0) } }

    private func match(_ id: String) -> FarMatch? { matches.first { $0.id == id } }

    private func row(_ match: FarMatch) -> Row {
        let players =
            letters[match.id]?.players(named: match.names).map(\.name)
            ?? match.names.enumerated().map { $1 ?? "Player \($0 + 1)" }
        let others = players.indices.filter { $0 != match.seat }.map { players[$0] }
        let canOpen = letters[match.id] != nil && problems[match.id] == nil
        return Row(
            id: match.id, others: others, state: state(match), canOpen: canOpen,
            isOver: match.isOver || letters[match.id]?.game.winner != nil)
    }

    private func state(_ match: FarMatch) -> State {
        switch problems[match.id] {
        case .tooNew: return .tooNew
        case .unreadable: return .unreadable
        case nil: break
        }
        guard let letter = letters[match.id] else { return match.isOver ? .abandoned : .waiting(for: nil) }
        let players = letter.players(named: match.names)
        if let winner = letter.game.winner {
            return .solved(by: players[winner].name, isPlayer: winner == match.seat)
        }
        if match.isOver { return .abandoned }
        if letter.activePerson == match.seat { return match.holdsTurn ? .yours : .arriving }
        if outbox[match.id] != nil, isInTrouble { return .unsent }
        return .waiting(for: letter.activePerson.flatMap { match.names[$0] })
    }

    // MARK: - Keeping in Step

    /// Sends what is owed and fetches what has come. A call that comes while it works is answered
    /// by one more round.
    public func refresh() async {
        hasMoreWork = true
        guard !isWorking else { return }
        isWorking = true
        while hasMoreWork {
            hasMoreWork = false
            await work()
        }
        isWorking = false
    }

    private func work() async {
        isOpen = service.isOpen
        guard isOpen else {
            matches = []
            return
        }
        // A move made here goes out before anything else is fetched.
        for match in matches where outbox[match.id] != nil { await settle(match.id) }
        do {
            matches = try await service.matches()
            isInTrouble = false
        } catch {
            isInTrouble = true
            return
        }
        for match in matches {
            await take(match)
            await settle(match.id)
        }
        let current = Set(matches.map(\.id))
        outbox = outbox.filter { current.contains($0.key) }
        letters = letters.filter { current.contains($0.key) }
        remote = remote.filter { current.contains($0.key) }
    }

    /// Reads what the service has, and keeps whichever copy of the letter is further along.
    private func take(_ match: FarMatch) async {
        let id = match.id
        guard !match.data.isEmpty else {
            // Whoever began the match was cut off before the letter was sent.
            if match.holdsTurn, match.seat == 0, letters[id] == nil { deal(match) }
            return
        }
        let known = letters[id]
        let waiting = known == nil ? outbox[id] : nil
        let read = await Task.detached { () -> (Result<FarLetter, FarLetter.Problem>, FarLetter?) in
            do throws(FarLetter.Problem) {
                let arrived = try FarLetter(data: match.data, known: known)
                return (.success(arrived), waiting.flatMap { try? FarLetter(data: $0, known: arrived) })
            } catch { return (.failure(error), nil) }
        }.value
        switch read.0 {
        case .success(let arrived) where arrived.setup.people != match.names.count: problems[id] = .unreadable
        case .failure(let problem): problems[id] = problem
        case .success(let arrived):
            problems[id] = nil
            remote[id] = arrived
            // The player may have moved while this was being read.
            let own = letters[id] ?? read.1
            if let own, own.continues(arrived) {
                set(own, for: id)
            } else {
                outbox[id] = nil
                set(arrived, for: id)
            }
            if match.isOver || letters[id]?.entries == arrived.entries { outbox[id] = nil }
        }
    }

    private func deal(_ match: FarMatch) {
        let people = match.names.count
        let setup = FarLetter.Setup(
            seed: .random(in: .min ... .max), people: people, bots: max(0, 3 - people), level: .clerk)
        if setup.isPlayable { set(FarLetter(setup: setup), for: match.id) }
    }

    private func set(_ letter: FarLetter, for id: String) {
        guard letters[id]?.entries != letter.entries || letters[id]?.setup != letter.setup else { return }
        letters[id] = letter
        didChange(id)
    }

    /// While this device holds the turn it does whatever isn't up to a person: it seats stand-ins
    /// for people who left, makes the computer players' moves, and hands the turn on.
    private func settle(_ id: String) async {
        guard let match = match(id), match.holdsTurn, !match.isOver, problems[id] == nil, let letter = letters[id]
        else { return }
        var draft = letter
        for seat in match.departed.sorted() { draft.leave(seat) }
        let arrived = remote[id]
        if arrived?.entries == draft.entries, let late = draft.activePerson, late != match.seat,
            now().timeIntervalSince(draft.sentAt) > Self.certainty
        {
            draft.leave(late)
        }
        let start = draft
        let settled = await Task.detached {
            var settled = start
            settled.letBotsMove()
            return settled
        }.value
        guard letters[id]?.entries == letter.entries else {
            hasMoreWork = true
            return
        }
        set(settled, for: id)
        if settled.entries != arrived?.entries || arrived == nil { await send(settled, in: match) }
    }

    private func send(_ letter: FarLetter, in match: FarMatch) async {
        let id = match.id
        guard let data = try? letter.data(sentAt: now()) else { return }
        outbox[id] = data
        do {
            let winner = letter.game.winner
            if winner != nil {
                try await service.finish(id, data: data, winner: winner)
            } else if letter.activePerson == match.seat {
                try await service.save(id, data: data)
            } else {
                try await service.pass(id, data: data, to: order(letter, from: match.seat))
            }
            remote[id] = letter
            if outbox[id] == data { outbox[id] = nil }
            guard let index = matches.firstIndex(where: { $0.id == id }) else { return }
            matches[index].data = data
            matches[index].holdsTurn = winner == nil && letter.activePerson == match.seat
            matches[index].isOver = winner != nil
        } catch { isInTrouble = true }
    }

    /// The person to move, then everyone else in order, and the sender last.
    private func order(_ letter: FarLetter, from sender: Int) -> [Int] {
        guard let active = letter.activePerson else { return [] }
        let people = letter.setup.people
        let round = (0..<people).map { (active + $0) % people }.filter { letter.isPerson($0) && $0 != sender }
        return letter.isPerson(sender) ? round + [sender] : round
    }

    // MARK: - What the Player Does

    /// Makes a move for the player. A move the rules refuse, or one out of turn, changes nothing.
    @discardableResult
    public func play(_ move: Move, in id: String) -> Bool {
        guard let match = match(id), match.holdsTurn, !match.isOver, var letter = letters[id],
            (try? letter.play(move, by: match.seat)) != nil
        else { return false }
        outbox[id] = try? letter.data(sentAt: now())
        set(letter, for: id)
        Task { await refresh() }
        return true
    }

    public func loadFriends() async { friends = await service.friends() }

    /// Begins a letter, and returns its match. Nil when that couldn't be done.
    public func begin(_ setup: FarLetter.Setup, inviting friends: [Friend]) async -> String? {
        guard !isBeginning, setup.isPlayable else { return nil }
        isBeginning = true
        defer { isBeginning = false }
        do {
            let match = try await service.begin(people: setup.people, inviting: friends)
            if self.match(match.id) == nil { matches.append(match) }
            if match.data.isEmpty, match.holdsTurn {
                set(FarLetter(setup: setup), for: match.id)
            } else {
                await take(match)
            }
            await refresh()
            return letters[match.id] == nil ? nil : match.id
        } catch {
            isInTrouble = true
            return nil
        }
    }

    /// Gives a letter up, or puts away one that is over.
    public func leave(_ id: String) async {
        guard let match = match(id) else { return }
        do {
            if !match.isOver {
                if match.holdsTurn, var letter = letters[id] {
                    letter.leave(match.seat)
                    letter.letBotsMove()
                    let data = try letter.data(sentAt: now())
                    let heirs = order(letter, from: match.seat)
                    if heirs.isEmpty {
                        try await service.finish(id, data: data, winner: letter.game.winner)
                    } else {
                        try await service.quit(id, handing: (data, heirs))
                    }
                } else {
                    try await service.quit(id, handing: nil)
                }
            }
            try await service.remove(id)
            matches.removeAll { $0.id == id }
            letters[id] = nil
            remote[id] = nil
            problems[id] = nil
            outbox[id] = nil
        } catch { isInTrouble = true }
    }
}
