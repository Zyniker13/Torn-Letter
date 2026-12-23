import ColorBook
import TornLetterBots
import TornLetterCore

/// The first letter anyone plays: a real one against two bots, with a guide who points at each
/// thing to do. Every step but the reading ones waits for the player to do it themselves.
public struct Lesson: Hashable, Sendable {
    public enum Step: Int, CaseIterable, Hashable, Sendable {
        case goal
        /// Tap one of your own scraps to see what it allows.
        case scraps
        /// Ask the marked question.
        case ask
        /// Read what the seal means.
        case seal
        /// Answer the question you owe. Both halves fail, so you choose what to admit.
        case answer
        /// Look into a rival's page of the notebook.
        case notebook
        /// Read that the lesson skips ahead.
        case skip
        /// Only one color and one name are left: call them.
        case call
        case done
    }

    /// Dealt so that each step has something to show. `LessonTests` plays it through.
    static let seed: UInt64 = 6
    public static let student = 0
    public static let rival = 1

    public private(set) var step: Step = .goal
    public private(set) var table: LetterTable

    public init(playerName: String) {
        table = LetterTable(
            players: [Player(name: playerName, kind: .person)] + LetterTable.opponents(2, level: .clerk),
            seed: Self.seed, origin: .lesson)
    }

    /// The guess the guide points at, in the steps that need one.
    public var marked: Guess? {
        switch step {
        case .ask: question
        case .call: solution
        default: nil
        }
    }

    public var title: String {
        switch step {
        case .goal: "One Color, One Name"
        case .scraps: "Your Two Scraps"
        case .ask: "Ask a Question"
        case .seal: "A Seal Means No"
        case .answer: "Ask One, Owe One"
        case .notebook: "The Notebook"
        case .skip: "A Few Turns Later"
        case .call: "Call the Letter"
        case .done: "Letter Solved"
        }
    }

    public var text: String {
        let rival = table.players[Self.rival].name
        let board = table.game.letter.board
        switch step {
        case .goal:
            return "An artist wrote to order one last color, and the letter was torn up. One color on this chart and "
                + "one name on this list are the answer. The name really belongs to the color. Be the first to find both."
        case .scraps:
            return "Each player holds two scraps: one true fact about the color, and one about the name. Nobody else "
                + "sees yours. Tap a scrap to see what it allows. Whatever it rules out is crossed out for you."
        case .ask:
            return "Tap the marked color and the name \(board.names[question.name].root), then ask \(rival) whether "
                + "that could be the answer."
        case .seal:
            return "\(rival) put a seal on the color, because \(rival)’s color scrap rules it out. All the scraps are "
                + "true, so one seal is enough: it can’t be the answer for anyone."
        case .answer:
            return "You asked \(rival), so \(rival) asks you. Both of your scraps rule this one out, but you only have "
                + "to admit one. Choose the half that gives less away."
        case .notebook:
            return "Everyone hears every answer. Open the notebook to see which scraps \(rival) could still be "
                + "holding, and tap one to see what it allows."
        case .skip:
            return "Now the others take their turns, and seals cover the board. Let’s skip ahead."
        case .call:
            return "Only one color and one name are left. Pick them and call the letter. Your rivals must all answer "
                + "a call, and if nobody can refuse it, you win."
        case .done:
            return "In a real letter your rivals are looking for it too, so don’t wait until everything is sealed. "
                + "A wrong call costs you: every rival answers it, and your turn ends."
        }
    }

    /// Whether the step only needs reading.
    public var isReading: Bool { [.goal, .seal, .skip, .done].contains(step) }

    // MARK: - Moving On

    /// Goes on from a step that only needs reading.
    public mutating func next() {
        switch step {
        case .goal: step = .scraps
        case .seal:
            // The rival's question is chosen by the lesson, so that both halves fail.
            try? table.play(.ask(seat: Self.student, returnQuestion), by: Self.rival)
            step = .answer
        case .skip:
            skipAhead()
            step = .call
        default: break
        }
    }

    public mutating func tappedScrap() { if step == .scraps { step = .ask } }

    public mutating func openedNotebook() { if step == .notebook { step = .skip } }

    /// Makes the student's move if it is the one the guide asked for.
    @discardableResult
    public mutating func play(_ move: Move) -> Bool {
        switch (step, move) {
        case (.ask, .ask(Self.rival, question)):
            guard (try? table.play(move, by: Self.student)) != nil else { return false }
            try? table.play(.answer(.notThatColor), by: Self.rival)
            step = .seal
        case (.answer, .answer):
            guard (try? table.play(move, by: Self.student)) != nil else { return false }
            step = .notebook
        case (.call, .call(solution)):
            guard (try? table.play(move, by: Self.student)) != nil else { return false }
            while let seat = table.game.activeSeat {
                guard (try? table.play(.answer(.possible), by: seat)) != nil else { break }
            }
            step = .done
        default: return false
        }
        return true
    }

    // MARK: - The Script

    var solution: Guess {
        Guess(color: table.game.letter.answerColor, name: table.game.letter.answerName)
    }

    /// A question the student could wonder about, which the rival must answer with a seal on
    /// the color.
    var question: Guess {
        let letter = table.game.letter
        let mine = (color: letter.colorScrap(Self.student).allows, name: letter.nameScrap(Self.student).allows)
        let theirs = (color: letter.colorScrap(Self.rival).allows, name: letter.nameScrap(Self.rival).allows)
        return Guess(
            color: mine.color.subtracting(theirs.color).first ?? 0,
            name: mine.name.intersection(theirs.name).first { $0 != letter.answerName } ?? 0)
    }

    /// A question both of the student's scraps rule out.
    var returnQuestion: Guess {
        let letter = table.game.letter
        let all = CellSet.all(Board.size)
        let color = all.subtracting(letter.colorScrap(Self.student).allows)
        let name = all.subtracting(letter.nameScrap(Self.student).allows)
        return Guess(color: color.first ?? 0, name: name.first ?? 0)
    }

    /// Plays on with careful questions and no calls until the seals leave the student one color
    /// and one name, and it is the student's turn.
    private mutating func skipAhead() {
        while true {
            let game = table.game
            let view = game.observation(for: Self.student)
            let settled = view.openColors.count == 1 && view.openNames.count == 1
            if settled, game.phase == .turn, game.turnSeat == Self.student { return }
            guard let seat = game.activeSeat, let move = scriptedMove(for: seat),
                (try? table.play(move, by: seat)) != nil
            else { return }
        }
    }

    private func scriptedMove(for seat: Int) -> Move? {
        let game = table.game
        switch game.phase {
        case .turn: return scriptedQuestion(to: game.letter.seats.filter { $0 != seat })
        case .owing: return scriptedQuestion(to: [game.turnSeat])
        case .question(_, _, let guess, _), .call(let guess, _, _):
            return game.truthfulAnswers(seat: seat, to: guess).first.map { .answer($0) }
        case .solved: return nil
        }
    }

    /// The first question about something the student still wonders about that will be refused,
    /// or else any question that can still be asked.
    private func scriptedQuestion(to targets: [Int]) -> Move? {
        let game = table.game
        let letter = game.letter
        let view = game.observation(for: Self.student)
        var spare: Move?
        for target in targets {
            for color in letter.board.colors.indices {
                for name in letter.board.names.indices {
                    let guess = Guess(color: color, name: name)
                    guard game.records[target].canBeAsked(guess) else { continue }
                    if spare == nil { spare = .ask(seat: target, guess) }
                    let useful =
                        view.openColors.contains(color) && !letter.colorScrap(target).allows.contains(color)
                        || view.openNames.contains(name) && !letter.nameScrap(target).allows.contains(name)
                            && letter.colorScrap(target).allows.contains(color)
                    if useful { return .ask(seat: target, guess) }
                }
            }
        }
        return spare
    }
}
