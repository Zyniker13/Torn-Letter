import ColorBook
import Foundation
import Testing

@testable import TornLetterCore

@Suite struct GameTests {
    let letter = Dealer.deal(pool: testPool, seats: 3, seed: 1)

    /// A guess for which `seat`'s two scraps give the wanted verdicts.
    func guess(for seat: Int, color: Bool, name: Bool) -> Guess {
        Guess(
            color: letter.board.colors.indices.first { letter.colorScrap(seat).allows.contains($0) == color }!,
            name: letter.board.names.indices.first { letter.nameScrap(seat).allows.contains($0) == name }!)
    }

    var solution: Guess { Guess(color: letter.answerColor, name: letter.answerName) }

    @Test func aQuestionIsAnsweredThenOwed() throws {
        var game = Game(letter: letter)
        let first = guess(for: 1, color: true, name: true)
        try game.play(.ask(seat: 1, first), by: 0)
        #expect(game.activeSeat == 1)
        try game.play(.answer(.possible), by: 1)
        #expect(game.records[1].allowedColors.contains(first.color))
        #expect(game.records[1].allowedNames.contains(first.name))

        // The player who answered now asks the player who asked, and nobody else.
        #expect(game.phase == .owing(asker: 1))
        let back = guess(for: 0, color: false, name: true)
        #expect(throws: RuleError.illegal) { try game.play(.ask(seat: 2, back), by: 1) }
        try game.play(.ask(seat: 0, back), by: 1)
        try game.play(.answer(.notThatColor), by: 0)
        #expect(game.records[0].sealedColors.contains(back.color))
        #expect(game.records[0].sealedNames.isEmpty)

        #expect(game.phase == .turn)
        #expect(game.turnSeat == 1)
    }

    @Test func answersMustBeTrue() throws {
        var game = Game(letter: letter)
        try game.play(.ask(seat: 1, guess(for: 1, color: false, name: true)), by: 0)
        #expect(throws: RuleError.illegal) { try game.play(.answer(.possible), by: 1) }
        #expect(throws: RuleError.illegal) { try game.play(.answer(.notThatName), by: 1) }
        try game.play(.answer(.notThatColor), by: 1)
    }

    @Test func whenBothHalvesFailThePlayerChoosesOne() {
        let game = Game(letter: letter)
        let both = guess(for: 1, color: false, name: false)
        #expect(game.truthfulAnswers(seat: 1, to: both) == [.notThatColor, .notThatName])
        #expect(game.truthfulAnswers(seat: 1, to: guess(for: 1, color: true, name: true)) == [.possible])
        for answer in game.truthfulAnswers(seat: 1, to: both) {
            var copy = Game(letter: letter)
            #expect(throws: Never.self) {
                try copy.play(.ask(seat: 1, both), by: 0)
                try copy.play(.answer(answer), by: 1)
            }
            // Only one half is admitted; the other stays unknown to the table.
            #expect(copy.records[1].sealedColors.count + copy.records[1].sealedNames.count == 1)
        }
    }

    @Test func aQuestionMustTeachSomething() throws {
        var game = Game(letter: letter)
        let refused = guess(for: 1, color: false, name: true)
        try game.play(.ask(seat: 1, refused), by: 0)
        try game.play(.answer(.notThatColor), by: 1)
        #expect(!game.mayAsk(2, 1, refused))
        #expect(!game.mayAsk(2, 1, Guess(color: refused.color, name: (refused.name + 1) % Board.size)))
        #expect(game.mayAsk(1, 0, refused))
        #expect(!game.mayAsk(1, 1, solution))
        #expect(!game.mayAsk(1, 0, Guess(color: Board.size, name: 0)))
    }

    @Test func aRightCallGoesRoundTheTableAndWins() throws {
        var game = Game(letter: letter, firstSeat: 2)
        try game.play(.call(solution), by: 2)
        #expect(game.activeSeat == 0)
        #expect(game.winner == nil)
        try game.play(.answer(.possible), by: 0)
        #expect(game.activeSeat == 1)
        try game.play(.answer(.possible), by: 1)
        #expect(game.winner == 2)
        #expect(game.activeSeat == nil)
        #expect(game.events.last == .solved(seat: 2, solution))
        #expect(throws: RuleError.notYourMove) { try game.play(.call(solution), by: 2) }
    }

    @Test func aWrongCallIsAnsweredByEveryRivalAndEndsTheTurn() throws {
        // A guess that seat 0 could believe, but that somebody can refuse.
        var game = Game(letter: letter)
        let view = game.observation(for: 0)
        let wrong = Guess(color: view.openColors.first { $0 != letter.answerColor }!, name: letter.answerName)
        try game.play(.call(wrong), by: 0)
        for seat in 1...2 {
            #expect(game.activeSeat == seat)
            try game.play(.answer(game.truthfulAnswers(seat: seat, to: wrong)[0]), by: seat)
        }
        #expect(game.winner == nil)
        #expect(game.events.contains(.refuted(seat: 0, wrong)))
        #expect(game.phase == .turn)
        #expect(game.turnSeat == 1)
        // The caller has shown that its own scraps allow the guess.
        #expect(game.records[0].allowedColors.contains(wrong.color))
        // Somebody sealed the color, so nobody can call it again.
        #expect(!game.mayCall(1, wrong))
    }

    @Test func aPlayerCannotCallWhatItsOwnScrapsRuleOut() {
        var game = Game(letter: letter)
        let impossible = guess(for: 0, color: false, name: true)
        #expect(!game.mayCall(0, impossible))
        #expect(throws: RuleError.illegal) { try game.play(.call(impossible), by: 0) }
    }

    @Test func onlyTheActiveSeatMayMove() {
        var game = Game(letter: letter)
        #expect(throws: RuleError.notYourMove) { try game.play(.call(solution), by: 1) }
        #expect(throws: RuleError.illegal) { try game.play(.answer(.possible), by: 0) }
        #expect(game == Game(letter: letter))
    }

    @Test func aGameSurvivesSaving() throws {
        var game = Game(letter: letter)
        try game.play(.ask(seat: 2, guess(for: 2, color: true, name: false)), by: 0)
        let restored = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(game))
        #expect(restored == game)
    }

    @Test func anObservationShowsNoRivalsScraps() {
        // Two letters on the same board that differ only in what the rivals hold look the same.
        let game = Game(letter: letter)
        let swapped = Letter(
            board: letter.board, catalogue: letter.catalogue,
            colorScraps: [letter.colorScraps[0], letter.colorScraps[2], letter.colorScraps[1]],
            nameScraps: [letter.nameScraps[0], letter.nameScraps[2], letter.nameScraps[1]])
        #expect(game.observation(for: 0) == Game(letter: swapped).observation(for: 0))
        #expect(game.observation(for: 1) != Game(letter: swapped).observation(for: 1))
    }
}
