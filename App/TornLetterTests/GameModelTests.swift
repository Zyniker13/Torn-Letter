import ColorBook
import SwiftUI
import Testing
import TornLetterBots
import TornLetterCore
import TornLetterPlay

@testable import TornLetter

@MainActor
@Suite struct GameModelTests {
    private func makeModel(_ arguments: String...) -> GameModel {
        GameModel(launch: LaunchOptions(["--fresh", "--fast"] + arguments))
    }

    private var threePlayers: [Player] {
        [Player(name: "Alice", kind: .person)] + LetterTable.opponents(2, level: .clerk)
    }

    /// Waits until the bots have stopped at `isReady`, and fails if that takes too long.
    private func wait(for model: GameModel, until isReady: (GameModel) -> Bool) async throws {
        for _ in 0..<2_000 {
            if isReady(model) { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("the table never became ready")
    }

    @Test func theFirstLaunchOpensTheLesson() {
        let model = makeModel()
        #expect(model.lesson != nil)
        #expect(model.table != nil)
        model.finishLesson()
        #expect(model.lesson == nil)
        #expect(model.table == nil)
        #expect(model.isLessonDone)
        #expect(makeModel("--skip-lesson").lesson == nil)
    }

    @Test func aLetterPlaysToItsEnd() async throws {
        let model = makeModel("--skip-lesson", "--seed", "4")
        model.startLetter(players: threePlayers)
        #expect(model.canContinue)
        while !model.isSolved {
            try await wait(for: model) { $0.isSolved || $0.isViewersMove }
            guard !model.isSolved, let view = model.view, let table = model.table else { break }
            switch view.phase {
            case .question(_, _, let guess, _), .call(let guess, _, _):
                let answer = try #require(table.game.truthfulAnswers(seat: 0, to: guess).first)
                #expect(model.play(.answer(answer)))
            case .turn, .owing:
                let target = view.phase == .turn ? 1 : view.turnSeat
                let guesses = view.board.colors.indices.flatMap { color in
                    view.board.names.indices.map { Guess(color: color, name: $0) }
                }
                let guess = try #require(guesses.first { table.game.mayAsk(0, target, $0) })
                #expect(model.play(.ask(seat: target, guess)))
            case .solved: break
            }
        }
        #expect(model.isSolved)
        #expect(model.record.played == 1)
        #expect(!model.canContinue)
    }

    @Test func aSharedDeviceIsHandedOverBeforeScrapsShow() throws {
        let model = makeModel("--skip-lesson", "--seed", "4")
        model.startLetter(players: ["Alice", "Bob", "Carol"].map { Player(name: $0, kind: .person) })
        let first = try #require(model.handOffSeat)
        #expect(model.view == nil)
        model.takeDevice()
        #expect(model.viewer == first)
        #expect(model.handOffSeat == nil)

        let asked = (first + 1) % 3
        #expect(model.play(.ask(seat: asked, Guess(color: 0, name: 0))))
        #expect(model.handOffSeat == asked)
        #expect(!model.isViewersMove)
    }

    @Test func leavingAndContinuingKeepsTheLetter() async throws {
        let model = makeModel("--skip-lesson", "--seed", "4")
        model.startLetter(players: threePlayers)
        try await wait(for: model) { $0.isViewersMove }
        let table = model.table
        model.leaveTable()
        #expect(model.table == nil)
        model.continueLetter()
        #expect(model.table == table)
    }

    @Test func aRefusedMoveChangesNothing() async throws {
        let model = makeModel("--skip-lesson", "--seed", "4")
        model.startLetter(players: threePlayers)
        try await wait(for: model) { $0.isViewersMove }
        let table = model.table
        #expect(!model.play(.ask(seat: 0, Guess(color: 0, name: 0))))
        #expect(model.table == table)
    }

    @Test func everySealHasItsOwnSymbol() {
        #expect(Set(SealStyle.all.map(\.symbol)).count == Dealer.seatCounts.upperBound)
    }

    @Test func dayNumbersReadAsDates() throws {
        let date = try #require(
            Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12)))
        #expect(GameModel.dayNumber(date) == 20_261_203)
    }

    @Test func movesMakeSoundsUnlessTheyAreOff() {
        for hasSound in [true, false] {
            var heard: [Cue] = []
            let model = GameModel(launch: LaunchOptions(["--fresh", "--fast"])) { heard.append($0) }
            model.preferences.hasSound = hasSound
            model.nextLessonStep()
            if let scrap = model.view?.ownColorScrap { model.tapScrap(scrap) }
            guard let marked = model.lesson?.marked else {
                Issue.record("the lesson marks a question")
                return
            }
            #expect(model.play(.ask(seat: Lesson.rival, marked)))
            #expect(heard == (hasSound ? [.sealed] : []))
        }
    }

    @Test func settingsFromAnEarlierVersionAreKept() throws {
        let old = Data(#"{"playerName":"Alice","pace":"quick","showsColorWords":true}"#.utf8)
        let settings = try JSONDecoder().decode(Preferences.self, from: old)
        #expect(settings.playerName == "Alice")
        #expect(settings.pace == .quick)
        #expect(settings.showsColorWords)
        #expect(settings.hasSound)
    }

    @Test func aFarLetterPlaysToItsEnd() async throws {
        let model = makeModel("--skip-lesson", "--far", "--seed", "5")
        model.online.watch()
        try await wait(for: model) { $0.online.desk.isOpen }
        let setup = FarLetter.Setup(seed: model.newSeed(), people: 3, bots: 1, level: .apprentice)
        let id = try #require(await model.online.desk.begin(setup, inviting: []))
        model.openFar(id)
        #expect(model.viewer == 0)
        #expect(!model.canContinue, "a far letter isn't kept as this device's own")
        var rng = SeededRNG(seed: 1)
        var lastCount = 0
        while !model.isSolved {
            try await wait(for: model) { $0.isViewersMove || $0.isSolved }
            guard model.isViewersMove, let view = model.view, let table = model.table else { break }
            #expect(model.handOffSeat == nil)
            #expect(table.game.events.count >= lastCount, "the table never goes back")
            lastCount = table.game.events.count
            let move = try #require(Bot(level: .clerk).move(view, rng: &rng))
            #expect(model.play(move))
        }
        #expect(model.isSolved)
        #expect(model.table?.origin == .far)
        #expect(model.record == PlayerRecord())
        model.leaveTable()
        try await wait(for: model) { $0.online.desk.rows.first?.isOver == true }
        await model.leaveFar(id)
        #expect(model.online.desk.rows.isEmpty)
    }

    @Test func leavingAFarLetterStopsItOnTheScreenOnly() async throws {
        let model = makeModel("--skip-lesson", "--far", "--seed", "5")
        model.online.watch()
        try await wait(for: model) { $0.online.desk.isOpen }
        let setup = FarLetter.Setup(seed: 5, people: 2, bots: 1, level: .apprentice)
        let id = try #require(await model.online.desk.begin(setup, inviting: []))
        model.openFar(id)
        #expect(model.play(.ask(seat: 1, Guess(color: 0, name: 0))))
        model.leaveTable()
        // Bob answers, and asks in return.
        try await wait(for: model) { $0.online.desk.turnsWaiting == 1 }
        #expect(model.table == nil)
        model.openFar(id)
        try await wait(for: model) { $0.isViewersMove }
        #expect(model.table?.game == model.online.desk.letter(id)?.game)
    }

    @Test func signedOutThereAreNoFarLetters() async throws {
        let model = makeModel("--skip-lesson")
        model.online.watch()
        await model.online.desk.refresh()
        #expect(!model.online.desk.isOpen)
        #expect(await model.online.desk.begin(.init(seed: 1, people: 9, bots: 0, level: .clerk), inviting: []) == nil)
    }
}
