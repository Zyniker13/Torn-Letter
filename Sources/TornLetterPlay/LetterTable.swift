import ColorBook
import TornLetterBots
import TornLetterCore

/// Someone at the table: a person using this device, or a computer player.
public struct Player: Hashable, Sendable, Codable {
    public enum Kind: Hashable, Sendable, Codable {
        case person
        case bot(BotLevel)
    }

    public var name: String
    public var kind: Kind

    public init(name: String, kind: Kind) {
        self.name = name
        self.kind = kind
    }

    public var isPerson: Bool { kind == .person }
}

/// Where a letter came from.
public enum Origin: Hashable, Sendable, Codable {
    case ordinary
    /// The letter everyone gets on one day, written as year, month, and day: 20261223.
    case daily(Int)
    case lesson
    /// Played with people on other devices.
    case far
}

/// One letter being played on this device. It can be saved at any moment and picked up later.
public struct LetterTable: Hashable, Sendable, Codable {
    public let origin: Origin
    public let players: [Player]
    public private(set) var game: Game
    private var rng: SeededRNG

    public init(players: [Player], seed: UInt64, firstSeat: Int = 0, origin: Origin = .ordinary) {
        let pool = Dealer.pool(from: .ridgway1912)
        self.origin = origin
        self.players = players
        game = Game(letter: Dealer.deal(pool: pool, seats: players.count, seed: seed), firstSeat: firstSeat)
        // A separate stream, so what the bots do never shows how the letter was dealt.
        rng = SeededRNG(seed: SeededRNG.dealSeed(sessionSeed: seed, index: 1))
    }

    /// A letter played with people on other devices. `FarLetter` makes the moves; this shows them.
    init(far game: Game, players: [Player]) {
        origin = .far
        self.players = players
        self.game = game
        rng = SeededRNG(seed: 0)
    }

    /// The letter of the day: three players, two clerks, and the same letter for everyone.
    public static func daily(day: Int, playerName: String) -> LetterTable {
        LetterTable(
            players: [Player(name: playerName, kind: .person)] + opponents(2, level: .clerk),
            seed: SeededRNG.dealSeed(sessionSeed: 0x746f_726e, index: UInt64(day)), origin: .daily(day))
    }

    public static func opponents(_ count: Int, level: BotLevel) -> [Player] {
        ["Ada", "Felix", "Nora", "Hugo"].prefix(count).map { Player(name: $0, kind: .bot(level)) }
    }

    public var people: [Int] { players.indices.filter { players[$0].isPerson } }

    /// The person who has to act, if it is a person's move.
    public var activePerson: Int? { game.activeSeat.flatMap { players[$0].isPerson ? $0 : nil } }

    public mutating func play(_ move: Move, by seat: Int) throws(RuleError) {
        try game.play(move, by: seat)
    }

    /// The table after the next computer player's move, or nil when it isn't a bot's move.
    /// It can take a moment, so the screen works it out away from the main thread.
    public func afterBotMove() -> LetterTable? {
        guard let seat = game.activeSeat, case .bot(let level) = players[seat].kind else { return nil }
        var next = self
        guard let move = Bot(level: level).move(game.observation(for: seat), rng: &next.rng),
            (try? next.play(move, by: seat)) != nil
        else { return nil }
        return next
    }
}
