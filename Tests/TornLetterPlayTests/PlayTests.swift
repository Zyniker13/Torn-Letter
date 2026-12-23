import ColorBook
import Foundation
import Testing
import TornLetterBots
import TornLetterCore

@testable import TornLetterPlay

@Suite struct LessonTests {
    @Test func theLessonCanBeFollowedToTheEnd() throws {
        var lesson = Lesson(playerName: "Alice")
        #expect(lesson.marked == nil)
        lesson.next()
        #expect(lesson.step == .scraps)
        lesson.next()
        #expect(lesson.step == .scraps, "a step that asks for something waits for it")
        lesson.tappedScrap()

        #expect(lesson.step == .ask)
        let question = try #require(lesson.marked)
        let other = Guess(color: (question.color + 1) % Board.size, name: question.name)
        let move1 = lesson.play(.ask(seat: Lesson.rival, other))
        #expect(!move1)
        let move2 = lesson.play(.ask(seat: 2, question))
        #expect(!move2)
        let move3 = lesson.play(.ask(seat: Lesson.rival, question))
        #expect(move3)
        #expect(lesson.step == .seal)
        #expect(lesson.table.game.records[Lesson.rival].sealedColors.contains(question.color))

        lesson.next()
        #expect(lesson.step == .answer)
        guard case .question(Lesson.rival, Lesson.student, let owed, true) = lesson.table.game.phase else {
            Issue.record("the rival should be asking the student")
            return
        }
        #expect(lesson.table.game.truthfulAnswers(seat: Lesson.student, to: owed).count == 2)
        let move4 = lesson.play(.answer(.notThatName))
        #expect(move4)

        #expect(lesson.step == .notebook)
        lesson.openedNotebook()
        lesson.next()
        #expect(lesson.step == .call)
        let view = lesson.table.game.observation(for: Lesson.student)
        let call = try #require(lesson.marked)
        #expect(view.openColors.single == call.color)
        #expect(view.openNames.single == call.name)
        let move5 = lesson.play(.call(question))
        #expect(!move5)
        let move6 = lesson.play(.call(call))
        #expect(move6)
        #expect(lesson.step == .done)
        #expect(lesson.table.game.winner == Lesson.student)
    }

    @Test func theLessonWorksWithEitherAnswer() {
        for answer in [Answer.notThatColor, .notThatName] {
            var lesson = Lesson(playerName: "Alice")
            lesson.next()
            lesson.tappedScrap()
            let move7 = lesson.play(.ask(seat: Lesson.rival, lesson.question))
            #expect(move7)
            lesson.next()
            let move8 = lesson.play(.answer(answer))
            #expect(move8)
            lesson.openedNotebook()
            lesson.next()
            let move9 = lesson.play(.call(lesson.solution))
            #expect(move9)
            #expect(lesson.table.game.winner == Lesson.student)
        }
    }
}

@Suite struct TableTests {
    @Test func botsPlayUntilAPersonIsNeeded() throws {
        var table = LetterTable(
            players: [Player(name: "Alice", kind: .person)] + LetterTable.opponents(3, level: .clerk), seed: 3,
            firstSeat: 1)
        #expect(table.activePerson == nil)
        while table.activePerson == nil, table.game.winner == nil { table = try #require(table.afterBotMove()) }
        #expect(table.activePerson == 0)
        #expect(table.afterBotMove() == nil)
    }

    @Test func aSavedTableContinuesTheSameWay() throws {
        var table = LetterTable(players: LetterTable.opponents(3, level: .clerk), seed: 8)
        for _ in 0..<5 { table = try #require(table.afterBotMove()) }
        var restored = try JSONDecoder().decode(LetterTable.self, from: JSONEncoder().encode(table))
        #expect(restored == table)
        while table.game.winner == nil {
            table = try #require(table.afterBotMove())
            restored = try #require(restored.afterBotMove())
        }
        #expect(restored == table)
    }

    @Test func theDailyLetterIsTheSameForEveryone() {
        let first = LetterTable.daily(day: 20_261_223, playerName: "Alice")
        let second = LetterTable.daily(day: 20_261_223, playerName: "Bob")
        #expect(first.game == second.game)
        #expect(first.game != LetterTable.daily(day: 20_261_224, playerName: "Alice").game)
    }

    @Test func linesReadNaturally() throws {
        var table = LetterTable(
            players: [Player(name: "Alice", kind: .person)] + LetterTable.opponents(2, level: .clerk), seed: 1)
        let guess = Guess(color: 0, name: 0)
        let name = table.game.letter.board.names[0].root
        try table.play(.ask(seat: 1, guess), by: 0)
        let event = try #require(table.game.events.last)
        #expect(table.line(for: event, viewer: 0) == "You ask Ada: could it be this color, called \(name)?")
        let heardByAda = table.line(for: event, viewer: 1)
        #expect(heardByAda == "Alice asks you: could it be this color, called \(name)?")
        #expect(table.line(for: .refuted(seat: 0, guess), viewer: 0) == "Your call was wrong.")
        #expect(table.line(for: .refuted(seat: 1, guess), viewer: 0) == "Ada’s call was wrong.")
        #expect(table.line(for: event, viewer: nil, describingColors: true).contains("could it be the "))
    }

    /// A player who can't see the colors must be able to apply every scrap from the words alone.
    @Test(arguments: [UInt64(1), 2, 3]) func descriptionsAgreeWithTheScraps(seed: UInt64) throws {
        let board = LetterTable(players: LetterTable.opponents(3, level: .clerk), seed: seed).game.letter.board
        let half = Board.size / 2
        func place(_ rank: String) throws -> Int { Int(rank.prefix(while: \.isNumber)) ?? 1 }
        for scrap in ScrapCatalogue(board: board).colors {
            let (axis, word, count): (Int, String, Int)
            switch scrap.fact {
            case .lightest(let size): (axis, word, count) = (0, "lightest", size)
            case .darkest(let size): (axis, word, count) = (0, "darkest", size)
            case .boldest(let size): (axis, word, count) = (1, "boldest", size)
            case .softest(let size): (axis, word, count) = (1, "softest", size)
            default: continue
            }
            for cell in board.colors.indices {
                let rank = board.ranks(ofColor: cell)[axis]
                let fromNearEnd = try place(rank)
                let position = rank.hasSuffix(word) ? fromNearEnd : Board.size + 1 - fromNearEnd
                #expect(scrap.allows.contains(cell) == (position <= count), "\(rank) against the \(count) \(word)")
                #expect(fromNearEnd <= half)
            }
        }
    }

    @Test func colorsAreDescribedInWords() {
        let board = LetterTable(players: LetterTable.opponents(3, level: .clerk), seed: 1).game.letter.board
        let descriptions = board.colors.indices.map(board.description(ofColor:))
        #expect(Set(descriptions).count == Board.size)
        #expect(descriptions.contains { $0.contains(". Lightest, ") || $0.contains(". lightest, ") })
        #expect(ordinal(1, "lightest") == "lightest")
        #expect(
            [2, 3, 4, 11, 12, 13, 21, 22].map { ordinal($0, "x") }
                == ["2nd x", "3rd x", "4th x", "11th x", "12th x", "13th x", "21st x", "22nd x"])
    }
}
