import Foundation
import Observation
import SwiftUI
import TornLetterBots
import TornLetterCore
import TornLetterPlay

/// The board positions a tapped scrap allows.
struct Highlight: Equatable {
    var colors: CellSet?
    var names: CellSet?
    var text: String
}

@MainActor
@Observable
final class GameModel {
    /// The letter on the table, or nil on the menu.
    private(set) var table: LetterTable?
    /// The first lesson, while it runs. Its own table is shown in place of an ordinary one.
    private(set) var lesson: Lesson?
    /// The seat of the person looking at the screen.
    private(set) var viewer: Int?
    var selectedColor: Int?
    var selectedName: Int?
    private(set) var highlight: Highlight?
    private(set) var isLessonDone: Bool
    private(set) var record: PlayerRecord
    var preferences: Preferences { didSet { store.save(preferences, .preferences) } }

    private let options: LaunchOptions
    private let store: GameStore
    /// Makes a sound. The tests listen here.
    private let sound: (Cue) -> Void
    private var savedTable: LetterTable?
    private var botTask: Task<Void, Never>?

    init(launch options: LaunchOptions = LaunchOptions(), sound: @escaping (Cue) -> Void = { _ in }) {
        self.options = options
        self.sound = sound
        store = GameStore(keeps: !options.isFresh)
        record = store.load(PlayerRecord.self, .record) ?? PlayerRecord()
        preferences = store.load(Preferences.self, .preferences) ?? Preferences()
        isLessonDone = options.skipsLesson || store.load(Bool.self, .lessonDone) ?? false
        savedTable = store.load(LetterTable.self, .table)
        if !isLessonDone { startLesson() }
    }

    // MARK: - Starting and Leaving

    var canContinue: Bool { savedTable != nil }

    func startLesson() {
        stopBots()
        let lesson = Lesson(playerName: preferences.playerName)
        self.lesson = lesson
        show(lesson.table, viewer: Lesson.student)
    }

    func finishLesson() {
        isLessonDone = true
        store.save(true, .lessonDone)
        lesson = nil
        leaveTable()
    }

    func startLetter(players: [Player]) {
        let seed = options.seed ?? UInt64.random(in: .min ... .max)
        begin(LetterTable(players: players, seed: seed, firstSeat: Int(seed % UInt64(players.count))))
    }

    static func dayNumber(_ date: Date = .now) -> Int {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return (day.year ?? 0) * 10_000 + (day.month ?? 0) * 100 + (day.day ?? 0)
    }

    var isDailyPlayed: Bool { record.dailyPlayed.contains(Self.dayNumber()) }

    func startDaily() { begin(.daily(day: Self.dayNumber(), playerName: preferences.playerName)) }

    func continueLetter() {
        guard let savedTable else { return }
        begin(savedTable)
    }

    func leaveTable() {
        stopBots()
        table = nil
        viewer = nil
        clearSelection()
    }

    private func begin(_ table: LetterTable) {
        lesson = nil
        show(table, viewer: table.people.count == 1 ? table.people.first : nil)
        keep(table)
        runBots()
    }

    private func show(_ table: LetterTable, viewer: Int?) {
        self.table = table
        self.viewer = viewer
        clearSelection()
    }

    // MARK: - What the Screen Shows

    /// What the person at the screen can see.
    var view: SeatView? {
        guard let table, let viewer else { return nil }
        return table.game.observation(for: viewer)
    }

    var isSolved: Bool { table?.game.winner != nil }

    /// The person who must take the device before play goes on.
    var handOffSeat: Int? {
        guard lesson == nil, let person = table?.activePerson, person != viewer else { return nil }
        return person
    }

    func takeDevice() {
        viewer = handOffSeat
        clearSelection()
    }

    var isViewersMove: Bool { viewer != nil && table?.game.activeSeat == viewer }

    var selection: Guess? {
        guard let selectedColor, let selectedName else { return nil }
        return Guess(color: selectedColor, name: selectedName)
    }

    /// The guess the table is waiting to hear an answer to.
    var openGuess: Guess? {
        switch table?.game.phase {
        case .question(_, _, let guess, _), .call(let guess, _, _): guess
        default: nil
        }
    }

    // MARK: - Tapping

    func tapColor(_ cell: Int) {
        selectedColor = selectedColor == cell ? nil : cell
        highlight = nil
    }

    func tapName(_ cell: Int) {
        selectedName = selectedName == cell ? nil : cell
        highlight = nil
    }

    func tapScrap(_ scrap: ColorScrap) {
        toggle(Highlight(colors: scrap.allows, text: scrap.fact.text))
    }

    func tapScrap(_ scrap: NameScrap) {
        toggle(Highlight(names: scrap.allows, text: scrap.fact.text))
    }

    private func toggle(_ new: Highlight) {
        highlight = highlight == new ? nil : new
        updateLesson { $0.tappedScrap() }
    }

    private func clearSelection() {
        selectedColor = nil
        selectedName = nil
        highlight = nil
    }

    func openedNotebook() { updateLesson { $0.openedNotebook() } }

    func nextLessonStep() {
        if lesson?.step == .done {
            finishLesson()
        } else {
            clearSelection()
            updateLesson { $0.next() }
        }
    }

    private func updateLesson(_ change: (inout Lesson) -> Void) {
        guard var changed = lesson else { return }
        change(&changed)
        lesson = changed
        table = changed.table
    }

    // MARK: - Moves

    /// Makes a move for the person at the screen. A move the rules refuse changes nothing.
    @discardableResult
    func play(_ move: Move) -> Bool {
        guard let viewer, var changed = table else { return false }
        if var lesson {
            guard lesson.play(move) else { return false }
            playSound(from: table, to: lesson.table)
            self.lesson = lesson
            table = lesson.table
            clearSelection()
            return true
        }
        guard (try? changed.play(move, by: viewer)) != nil else { return false }
        clearSelection()
        accept(changed)
        runBots()
        return true
    }

    private func accept(_ changed: LetterTable) {
        let heard = table?.game.events.count ?? 0
        playSound(from: table, to: changed)
        table = changed
        for event in changed.game.events.dropFirst(heard) {
            AccessibilityNotification.Announcement(
                changed.line(for: event, viewer: viewer, describingColors: true)
            ).post()
        }
        if changed.game.winner == nil { keep(changed) } else { finish(changed) }
    }

    /// A move can make several things happen at once. The last is the one that matters.
    private func playSound(from old: LetterTable?, to new: LetterTable) {
        let heard = old?.game.events.count ?? 0
        guard preferences.hasSound, let event = new.game.events.dropFirst(heard).last else { return }
        sound(Cue(event))
    }

    private func keep(_ table: LetterTable?) {
        savedTable = table
        store.save(table, .table)
    }

    private func finish(_ table: LetterTable) {
        keep(nil)
        guard table.people.count == 1, let person = table.people.first else { return }
        let won = table.game.winner == person
        record.played += 1
        if won { record.solved += 1 }
        if case .daily(let day) = table.origin {
            record.dailyPlayed.insert(day)
            if won { record.dailySolved.insert(day) }
        }
        store.save(record, .record)
    }

    // MARK: - Bots

    private var pause: Duration { .seconds(options.isFast ? 0.02 : preferences.pace.seconds) }

    private func stopBots() {
        botTask?.cancel()
        botTask = nil
    }

    /// Lets the computer players move, one at a time and slowly enough to follow, until a
    /// person has to act or the letter is solved.
    private func runBots() {
        stopBots()
        botTask = Task { [weak self] in
            while let self, let current = self.table, current.activePerson == nil, current.game.winner == nil {
                try? await Task.sleep(for: self.pause)
                let next = await Task.detached(priority: .userInitiated) { current.afterBotMove() }.value
                // The person may have left, or started another letter, in the meantime.
                guard !Task.isCancelled, let next, self.table == current else { return }
                self.accept(next)
            }
        }
    }
}
