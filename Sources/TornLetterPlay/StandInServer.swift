#if DEBUG
    import ColorBook
    import Foundation
    import TornLetterBots

    /// Stands in for Game Center in the tests: matches held in memory, with an account for each
    /// player. It keeps Game Center's rules: only the holder of the turn may write, and a turn that
    /// runs out goes to the next in line.
    @MainActor
    public final class StandInServer {
        struct Match {
            var players: [String]
            var turn: Int
            var line: [Int] = []
            var isOver = false
            var gone: Set<Int> = []
            var removed: Set<Int> = []
            var data = Data()
        }

        struct Refusal: Error {}

        var matches: [String: Match] = [:]
        private var accounts: [String: StandInAccount] = [:]

        public init() {}

        public func account(_ name: String) -> StandInAccount {
            let account = accounts[name] ?? StandInAccount(name: name, server: self)
            accounts[name] = account
            return account
        }

        var names: [String] { accounts.keys.sorted() }

        func changed(_ id: String, by name: String) {
            for player in matches[id]?.players ?? [] where player != name { accounts[player]?.didHear() }
        }

        /// The holder of the turn takes too long.
        func timeOut(_ id: String) {
            guard var match = matches[id], !match.line.isEmpty else { return }
            match.turn = match.line.removeFirst()
            matches[id] = match
        }

        /// Seats a computer that plays from an account of its own, through a desk of its own, as a
        /// person would. It moves whenever it is asked to.
        public func addAutomaticPlayer(_ name: String) {
            let account = account(name)
            let desk = FarDesk(service: account)
            var rng = SeededRNG(seed: 7)
            account.didHear = {
                Task {
                    await desk.refresh()
                    while let id = desk.rows.first(where: { $0.state == .yours })?.id,
                        let seat = desk.seat(in: id), let letter = desk.letter(id),
                        let move = Bot(level: .apprentice).move(letter.game.observation(for: seat), rng: &rng),
                        desk.play(move, in: id)
                    { await desk.refresh() }
                }
            }
        }
    }

    /// One player's view of a `StandInServer`.
    @MainActor
    public final class StandInAccount: MatchService {
        let name: String
        private let server: StandInServer
        public var isOpen = true
        /// When false, every request fails, as it does with no connection.
        var isConnected = true
        /// Called when someone else has changed one of this player's matches.
        public var didHear: @MainActor () -> Void = {}

        init(name: String, server: StandInServer) {
            self.name = name
            self.server = server
        }

        public func friends() async -> [Friend] {
            server.names.filter { $0 != name }.map { Friend(id: $0, name: $0) }
        }

        public func matches() async throws -> [FarMatch] {
            try connect()
            return server.matches.keys.sorted().compactMap { id in
                guard let match = server.matches[id], let seat = match.players.firstIndex(of: name),
                    !match.removed.contains(seat)
                else { return nil }
                return FarMatch(
                    id: id, seat: seat, names: match.players, holdsTurn: !match.isOver && match.turn == seat,
                    isOver: match.isOver, departed: match.gone, data: match.data)
            }
        }

        public func begin(people: Int, inviting friends: [Friend]) async throws -> FarMatch {
            try connect()
            let others = friends.map(\.name) + server.names.filter { name in !friends.contains { $0.name == name } }
            let players = [name] + others.filter { $0 != name }.prefix(people - 1)
            guard players.count == people else { throw StandInServer.Refusal() }
            let id = "match-\(server.matches.count)"
            server.matches[id] = StandInServer.Match(players: players, turn: 0)
            return FarMatch(id: id, seat: 0, names: players, holdsTurn: true)
        }

        public func save(_ id: String, data: Data) async throws { try write(id) { $0.data = data } }

        public func pass(_ id: String, data: Data, to seats: [Int]) async throws {
            guard let next = seats.first else { throw StandInServer.Refusal() }
            try write(id) {
                $0.data = data
                $0.turn = next
                $0.line = Array(seats.dropFirst())
            }
        }

        public func finish(_ id: String, data: Data, winner: Int?) async throws {
            try write(id) {
                $0.data = data
                $0.isOver = true
            }
        }

        public func quit(_ id: String, handing turn: (data: Data, seats: [Int])?) async throws {
            try connect()
            guard var match = server.matches[id], let seat = match.players.firstIndex(of: name), !match.isOver,
                (match.turn == seat) == (turn != nil)
            else { throw StandInServer.Refusal() }
            if let turn, let next = turn.seats.first {
                match.data = turn.data
                match.turn = next
                match.line = Array(turn.seats.dropFirst())
            }
            match.gone.insert(seat)
            server.matches[id] = match
            server.changed(id, by: name)
        }

        public func remove(_ id: String) async throws {
            try connect()
            guard let seat = server.matches[id]?.players.firstIndex(of: name) else { return }
            server.matches[id]?.removed.insert(seat)
        }

        private func connect() throws { if !isConnected { throw StandInServer.Refusal() } }

        private func write(_ id: String, _ change: (inout StandInServer.Match) -> Void) throws {
            try connect()
            guard var match = server.matches[id], !match.isOver, match.players[match.turn] == name else {
                throw StandInServer.Refusal()
            }
            change(&match)
            server.matches[id] = match
            server.changed(id, by: name)
        }
    }
#endif
