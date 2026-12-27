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
    /// Letters played with people on other devices.
    let online: Online
    /// The far letter on the table.
    private(set) var farID: String?
    /// How many of its entries are on the table. The rest are shown one at a time.
    private var farShown = 0
    private var farSeen: [String: Int] { didSet { store.save(farSeen, .farSeen) } }

    init(launch options: LaunchOptions = LaunchOptions(), sound: @escaping (Cue) -> Void = { _ in }) {
        self.options = options
        self.sound = sound
        let store = GameStore(keeps: !options.isFresh)
        self.store = store
        farSeen = store.load([String: Int].self, .farSeen) ?? [:]
        online = Online(launch: options, outbox: store.load([String: Data].self, .farOutbox) ?? [:]) {
            store.save($0, .farOutbox)
        }
        record = store.load(PlayerRecord.self, .record) ?? PlayerRecord()
        preferences = store.load(Preferences.self, .preferences) ?? Preferences()
        isLessonDone = options.skipsLesson || store.load(Bool.self, .lessonDone) ?? false
        savedTable = store.load(LetterTable.self, .table)
        online.desk.didChange = { [weak self] id in
            if id == self?.farID { self?.catchUp() }
        }
        online.didChoose = { [weak self] id in
            // A lesson isn't interrupted. The letter waits on the menu.
            if self?.lesson == nil { self?.openFar(id) }
        }
        if !isLessonDone { startLesson() }
    }

    // MARK: - Starting and Leaving

    var canContinue: Bool { savedTable != nil }

    func startLesson() {
        stopBots()
        farID = nil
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

    func newSeed() -> UInt64 { options.seed ?? .random(in: .min ... .max) }

    func startLetter(players: [Player]) {
        let seed = newSeed()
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
        farID = nil
        table = nil
        viewer = nil
        clearSelection()
    }

    private func begin(_ table: LetterTable) {
        lesson = nil
        farID = nil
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
        guard lesson == nil, farID == nil, let person = table?.activePerson, person != viewer else { return nil }
        return person
    }

    func takeDevice() {
        viewer = handOffSeat
        clearSelection()
    }

    var isViewersMove: Bool {
        if farID != nil, farState != .yours { return false }
        return viewer != nil && table?.game.activeSeat == viewer
    }

    /// How the far letter on the table stands, once everything that happened in it has been shown.
    var farState: FarDesk.State? {
        guard let farID, farShown == online.desk.letter(farID)?.entries.count else { return nil }
        return online.desk.state(of: farID)
    }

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
        if let farID {
            guard isViewersMove, online.desk.play(move, in: farID) else { return false }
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
        reveal(changed)
        if changed.game.winner == nil { keep(changed) } else { finish(changed) }
    }

    /// Puts what just happened on the table, and says it aloud.
    private func reveal(_ changed: LetterTable) {
        let heard = table?.game.events.count ?? 0
        playSound(from: table, to: changed)
        table = changed
        for event in changed.game.events.dropFirst(heard) {
            AccessibilityNotification.Announcement(
                changed.line(for: event, viewer: viewer, describingColors: true)
            ).post()
        }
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

    // MARK: - Far Letters

    /// Opens a letter played with people elsewhere, and shows what has happened since the last look.
    func openFar(_ id: String) {
        guard let letter = online.desk.letter(id), let seat = online.desk.seat(in: id) else { return }
        stopBots()
        lesson = nil
        farID = id
        let count = letter.entries.count
        // After a long time away, only the latest part.
        farShown = min(max(farSeen[id] ?? 0, count - 12), count)
        show(letter.table(named: online.desk.names(in: id), after: farShown), viewer: seat)
        catchUp()
    }

    /// Shows whatever is new in the far letter, one thing at a time. The player's own move comes
    /// first and at once.
    private func catchUp() {
        guard botTask == nil else { return }
        if let id = farID, let letter = online.desk.letter(id), farShown < letter.entries.count,
            case .move(seat: viewer, _) = letter.entries[farShown]
        {
            showNextEntry(of: letter, id)
        }
        botTask = Task { [weak self] in
            while let self, let id = self.farID, let letter = self.online.desk.letter(id),
                self.farShown < letter.entries.count
            {
                try? await Task.sleep(for: self.pause)
                // The person may have left, or opened another letter, in the meantime.
                guard !Task.isCancelled else { return }
                self.showNextEntry(of: self.online.desk.letter(id) ?? letter, id)
            }
            if !Task.isCancelled { self?.botTask = nil }
        }
    }

    private func showNextEntry(of letter: FarLetter, _ id: String) {
        // Another device's move may have replaced one that was made here too late.
        farShown = min(farShown + 1, letter.entries.count)
        reveal(letter.table(named: online.desk.names(in: id), after: farShown))
        farSeen[id] = farShown
    }

    func leaveFar(_ id: String) async {
        await online.desk.leave(id)
        if online.desk.letter(id) == nil { farSeen[id] = nil }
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
