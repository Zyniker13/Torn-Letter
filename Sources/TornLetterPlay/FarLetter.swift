import ColorBook
import Foundation
import TornLetterBots
import TornLetterCore

/// A letter played by people on their own devices. It is the deal's seed and everything that has
/// been done since, in order. Each device plays it again by the rules, so what arrives from
/// another device can't hold anything the rules don't allow.
public struct FarLetter: Hashable, Sendable {
    public struct Setup: Hashable, Sendable, Codable {
        public var seed: UInt64
        /// People sit first, in the order the match lists them. Computer players follow.
        public var people: Int
        public var bots: Int
        /// How well the computer players reason, and anyone who stands in for a person who left.
        public var level: BotLevel

        public init(seed: UInt64, people: Int, bots: Int, level: BotLevel) {
            self.seed = seed
            self.people = people
            self.bots = bots
            self.level = level
        }

        public var isPlayable: Bool {
            (2...5).contains(people) && (0...3).contains(bots) && Dealer.seatCounts.contains(people + bots)
        }
    }

    public enum Entry: Hashable, Sendable, Codable {
        case move(seat: Int, Move)
        /// A person gave up or ran out of time. A computer player has the seat from here on.
        case left(seat: Int)
    }

    public enum Problem: Error, Hashable, Sendable {
        /// It was written by a later version of the game.
        case tooNew
        case unreadable
    }

    /// What travels between devices.
    private struct Parcel: Codable {
        var version: Int
        var setup: Setup
        var entries: [Entry]
        var sentAt: Date
    }

    /// Read before anything else, because a later version may have changed the rest.
    private struct Version: Codable { var version: Int }

    /// Raise this when dealing, the rules, the bots, or the parcel changes, so that two versions of the game
    /// never play the same letter differently.
    static let version = 1

    public let setup: Setup
    public private(set) var entries: [Entry] = []
    public private(set) var game: Game
    /// The people whose seats a computer player has taken over.
    public private(set) var departed: Set<Int> = []
    /// When a device last sent this letter on.
    public private(set) var sentAt = Date.distantPast

    public init(setup: Setup) {
        precondition(setup.isPlayable, "a letter needs two to five people, and three to five players")
        self.setup = setup
        let pool = Dealer.pool(from: .ridgway1912)
        game = Game(letter: Dealer.deal(pool: pool, seats: setup.people + setup.bots, seed: setup.seed))
    }

    // MARK: - Sending and Receiving

    public func data(sentAt: Date) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(Parcel(version: Self.version, setup: setup, entries: entries, sentAt: sentAt))
    }

    /// Reads a letter that arrived. `known` is this device's copy: going on from it is quicker
    /// than dealing again.
    public init(data: Data, known: FarLetter? = nil) throws(Problem) {
        let decoder = JSONDecoder()
        guard let version = try? decoder.decode(Version.self, from: data).version else { throw .unreadable }
        guard version <= Self.version else { throw .tooNew }
        guard let parcel = try? decoder.decode(Parcel.self, from: data), parcel.setup.isPlayable else {
            throw .unreadable
        }
        if let known, known.setup == parcel.setup, parcel.entries.starts(with: known.entries) {
            self = known
        } else {
            self.init(setup: parcel.setup)
        }
        do {
            for entry in parcel.entries.dropFirst(entries.count) { try add(entry) }
        } catch { throw .unreadable }
        sentAt = parcel.sentAt
    }

    /// Whether this is the same letter, with everything in `other` and perhaps more.
    public func continues(_ other: FarLetter) -> Bool {
        setup == other.setup && entries.starts(with: other.entries)
    }

    // MARK: - Play

    public func isPerson(_ seat: Int) -> Bool { seat >= 0 && seat < setup.people && !departed.contains(seat) }

    /// The person everyone is waiting for, if it is a person's move.
    public var activePerson: Int? { game.activeSeat.flatMap { isPerson($0) ? $0 : nil } }

    /// Makes a move for a person.
    public mutating func play(_ move: Move, by seat: Int) throws(RuleError) {
        guard isPerson(seat) else { throw .notYourMove }
        try add(.move(seat: seat, move))
    }

    public mutating func leave(_ seat: Int) {
        guard isPerson(seat) else { return }
        departed.insert(seat)
        entries.append(.left(seat: seat))
    }

    /// Makes every move that is waiting on a computer player. Any device would choose the same
    /// ones, because the choices depend only on the letter so far.
    public mutating func letBotsMove() {
        while let seat = game.activeSeat, !isPerson(seat) {
            var rng = SeededRNG(seed: SeededRNG.dealSeed(sessionSeed: setup.seed, index: UInt64(entries.count) + 1))
            guard let move = Bot(level: setup.level).move(game.observation(for: seat), rng: &rng),
                (try? add(.move(seat: seat, move))) != nil
            else { return }
        }
    }

    private mutating func add(_ entry: Entry) throws(RuleError) {
        switch entry {
        case .move(let seat, let move):
            try game.play(move, by: seat)
            entries.append(entry)
        case .left(let seat):
            guard isPerson(seat) else { throw .illegal }
            leave(seat)
        }
    }

    // MARK: - Showing It

    /// Who sits where, by the names the match gives. Someone who hasn't joined yet has none.
    public func players(named names: [String?], departed: Set<Int>? = nil) -> [Player] {
        let departed = departed ?? self.departed
        let people = (0..<setup.people).map { seat in
            let name = (names.indices.contains(seat) ? names[seat] : nil) ?? "Player \(seat + 1)"
            return departed.contains(seat)
                ? Player(name: "\(name)’s stand-in", kind: .bot(setup.level)) : Player(name: name, kind: .person)
        }
        return people + LetterTable.opponents(setup.bots, level: setup.level)
    }

    /// The table as it stood after the first `count` entries, so that what happened while someone
    /// was away can be shown to them step by step.
    public func table(named names: [String?], after count: Int? = nil) -> LetterTable {
        var past = Game(letter: game.letter)
        var gone: Set<Int> = []
        for entry in entries.prefix(count ?? entries.count) {
            switch entry {
            // Each entry was checked when it was added.
            case .move(let seat, let move): try? past.play(move, by: seat)
            case .left(let seat): gone.insert(seat)
            }
        }
        return LetterTable(far: past, players: players(named: names, departed: gone))
    }
}
