/// A color and a name put forward together, in a question or in a call.
public struct Guess: Hashable, Sendable, Codable {
    public let color: Int
    public let name: Int

    public init(color: Int, name: Int) {
        self.color = color
        self.name = name
    }
}

public enum Answer: String, Hashable, Sendable, Codable, CaseIterable {
    /// Both of the player's scraps allow the guess.
    case possible
    case notThatColor
    case notThatName
}

public enum Move: Hashable, Sendable, Codable {
    case ask(seat: Int, Guess)
    case answer(Answer)
    case call(Guess)
}

/// Everything one player has told the table.
public struct Record: Hashable, Sendable, Codable {
    public internal(set) var allowedColors = CellSet()
    public internal(set) var allowedNames = CellSet()
    /// The colors and names under this player's seal.
    public internal(set) var sealedColors = CellSet()
    public internal(set) var sealedNames = CellSet()

    mutating func note(_ answer: Answer, to guess: Guess) {
        switch answer {
        case .possible:
            allowedColors.insert(guess.color)
            allowedNames.insert(guess.name)
        case .notThatColor: sealedColors.insert(guess.color)
        case .notThatName: sealedNames.insert(guess.name)
        }
    }

    /// Whether a player with this record could hold a scrap that allows these colors.
    public func fitsColor(_ allows: CellSet) -> Bool {
        allowedColors.isSubset(of: allows) && sealedColors.isDisjoint(with: allows)
    }

    public func fitsName(_ allows: CellSet) -> Bool {
        allowedNames.isSubset(of: allows) && sealedNames.isDisjoint(with: allows)
    }
}

public enum Phase: Hashable, Sendable, Codable {
    /// The player whose turn it is asks a question or calls the letter.
    case turn
    /// A question waits for its answer. When `owed` is true it is the question in return.
    case question(asker: Int, answerer: Int, Guess, owed: Bool)
    /// The player who has just answered asks the player whose turn it is.
    case owing(asker: Int)
    /// A call goes around the table; `next` answers now, and everyone up to the caller follows.
    case call(Guess, next: Int, refused: Bool)
    case solved(by: Int, Guess)
}

/// Something that happened at the table. Every player sees every event.
public enum Event: Hashable, Sendable, Codable {
    case asked(asker: Int, answerer: Int, Guess, owed: Bool)
    case answered(seat: Int, Guess, Answer)
    case called(seat: Int, Guess)
    case refuted(seat: Int, Guess)
    case solved(seat: Int, Guess)
}

public enum RuleError: Error, Hashable, Sendable {
    case notYourMove
    case illegal
}

/// What one seat can see: the board, everything said aloud, and its own two scraps. The bots
/// and the screen work from this alone, so neither can peek at a rival's scraps.
public struct SeatView: Hashable, Sendable {
    public let seat: Int
    public let board: Board
    public let catalogue: ScrapCatalogue
    public let ownColorScrap: ColorScrap
    public let ownNameScrap: NameScrap
    public let records: [Record]
    public let phase: Phase
    public let turnSeat: Int

    public var seatCount: Int { records.count }
    public var rivals: [Int] { records.indices.filter { $0 != seat } }

    /// Colors that nobody has sealed and this seat's own scrap allows.
    public var openColors: CellSet {
        records.reduce(ownColorScrap.allows) { $0.subtracting($1.sealedColors) }
    }

    /// Names that nobody has sealed and this seat's own scrap allows.
    public var openNames: CellSet {
        records.reduce(ownNameScrap.allows) { $0.subtracting($1.sealedNames) }
    }
}

/// The rules of Torn Letter for one letter, from the deal to the solving call.
public struct Game: Hashable, Sendable, Codable {
    public let letter: Letter
    /// The player whose turn it is. It stays with them while the question they owe is settled.
    public private(set) var turnSeat: Int
    public private(set) var phase: Phase = .turn
    public private(set) var records: [Record]
    public private(set) var events: [Event] = []

    public init(letter: Letter, firstSeat: Int = 0) {
        precondition(letter.seats.contains(firstSeat), "the first player must be at the table")
        self.letter = letter
        turnSeat = firstSeat
        records = Array(repeating: Record(), count: letter.seatCount)
    }

    /// The player everyone is waiting for, or nil once the letter is solved.
    public var activeSeat: Int? {
        switch phase {
        case .turn: turnSeat
        case .question(_, let answerer, _, _): answerer
        case .owing(let asker): asker
        case .call(_, let next, _): next
        case .solved: nil
        }
    }

    public var winner: Int? {
        if case .solved(let seat, _) = phase { seat } else { nil }
    }

    public func observation(for seat: Int) -> SeatView {
        SeatView(
            seat: seat, board: letter.board, catalogue: letter.catalogue,
            ownColorScrap: letter.colorScrap(seat), ownNameScrap: letter.nameScrap(seat),
            records: records, phase: phase, turnSeat: turnSeat)
    }

    // MARK: - What Is Allowed

    /// The answers a seat may truthfully give. Two answers are open only when both halves of
    /// the guess fail: then the player admits one, and chooses which.
    public func truthfulAnswers(seat: Int, to guess: Guess) -> [Answer] {
        var answers: [Answer] = []
        if !letter.colorScrap(seat).allows.contains(guess.color) { answers.append(.notThatColor) }
        if !letter.nameScrap(seat).allows.contains(guess.name) { answers.append(.notThatName) }
        return answers.isEmpty ? [.possible] : answers
    }

    /// Whether `asker` may put this guess to `answerer`: nothing under that player's own seal,
    /// and nothing they have already said yes to on both halves.
    public func mayAsk(_ asker: Int, _ answerer: Int, _ guess: Guess) -> Bool {
        guard asker != answerer, letter.seats.contains(answerer), onBoard(guess) else { return false }
        return records[answerer].canBeAsked(guess)
    }

    /// Whether `seat` may call this guess: both of its own scraps allow it, and nobody has
    /// sealed either half.
    public func mayCall(_ seat: Int, _ guess: Guess) -> Bool {
        guard onBoard(guess) else { return false }
        let view = observation(for: seat)
        return view.openColors.contains(guess.color) && view.openNames.contains(guess.name)
    }

    private func onBoard(_ guess: Guess) -> Bool {
        letter.board.colors.indices.contains(guess.color) && letter.board.names.indices.contains(guess.name)
    }

    private func canAskAnything(_ answerer: Int) -> Bool {
        letter.board.colors.indices.contains { color in
            letter.board.names.indices.contains { records[answerer].canBeAsked(Guess(color: color, name: $0)) }
        }
    }

    // MARK: - Play

    /// Makes a move for `seat`, or throws and changes nothing.
    public mutating func play(_ move: Move, by seat: Int) throws(RuleError) {
        guard seat == activeSeat else { throw .notYourMove }
        switch (phase, move) {
        case (.turn, .ask(let answerer, let guess)):
            try ask(asker: seat, answerer: answerer, guess, owed: false)
        case (.owing, .ask(let answerer, let guess)):
            guard answerer == turnSeat else { throw .illegal }
            try ask(asker: seat, answerer: answerer, guess, owed: true)
        case (.turn, .call(let guess)):
            guard mayCall(seat, guess) else { throw .illegal }
            events.append(.called(seat: seat, guess))
            // The caller's own scraps must allow the guess, so the table learns that much.
            records[seat].note(.possible, to: guess)
            phase = .call(guess, next: after(seat), refused: false)
        case (.question(let asker, _, let guess, let owed), .answer(let answer)):
            try note(answer, by: seat, to: guess)
            if !owed, canAskAnything(asker) {
                phase = .owing(asker: seat)
            } else {
                endTurn()
            }
        case (.call(let guess, _, let refused), .answer(let answer)):
            try note(answer, by: seat, to: guess)
            finishCall(guess, answeredBy: seat, refused: refused || answer != .possible)
        default:
            throw .illegal
        }
    }

    private mutating func ask(asker: Int, answerer: Int, _ guess: Guess, owed: Bool) throws(RuleError) {
        guard mayAsk(asker, answerer, guess) else { throw .illegal }
        events.append(.asked(asker: asker, answerer: answerer, guess, owed: owed))
        phase = .question(asker: asker, answerer: answerer, guess, owed: owed)
    }

    private mutating func note(_ answer: Answer, by seat: Int, to guess: Guess) throws(RuleError) {
        guard truthfulAnswers(seat: seat, to: guess).contains(answer) else { throw .illegal }
        records[seat].note(answer, to: guess)
        events.append(.answered(seat: seat, guess, answer))
    }

    /// The scraps fit only one color and one name, so a call that nobody can refuse is right.
    private mutating func finishCall(_ guess: Guess, answeredBy seat: Int, refused: Bool) {
        let next = after(seat)
        if next != turnSeat {
            phase = .call(guess, next: next, refused: refused)
        } else if refused {
            events.append(.refuted(seat: turnSeat, guess))
            endTurn()
        } else {
            events.append(.solved(seat: turnSeat, guess))
            phase = .solved(by: turnSeat, guess)
        }
    }

    private mutating func endTurn() {
        turnSeat = after(turnSeat)
        phase = .turn
    }

    private func after(_ seat: Int) -> Int { (seat + 1) % letter.seatCount }
}

extension Record {
    /// A question must be able to teach something: neither half is under this player's seal, and
    /// at least one half is still unanswered.
    public func canBeAsked(_ guess: Guess) -> Bool {
        !sealedColors.contains(guess.color) && !sealedNames.contains(guess.name)
            && !(allowedColors.contains(guess.color) && allowedNames.contains(guess.name))
    }
}
