import ColorBook
import Foundation
import Testing
import TornLetterBots
import TornLetterCore

@testable import TornLetterPlay

@Suite struct FarLetterTests {
    private let setup = FarLetter.Setup(seed: .max, people: 2, bots: 1, level: .clerk)

    private func move(_ letter: FarLetter) throws -> Move {
        var rng = SeededRNG(seed: UInt64(letter.entries.count))
        let seat = try #require(letter.game.activeSeat)
        return try #require(Bot(level: .clerk).move(letter.game.observation(for: seat), rng: &rng))
    }

    @Test func aLetterArrivesAsItWasSent() throws {
        var letter = FarLetter(setup: setup)
        while letter.game.winner == nil {
            if let person = letter.activePerson { try letter.play(move(letter), by: person) }
            letter.letBotsMove()
            let data = try letter.data(sentAt: Date(timeIntervalSince1970: 1_000))
            // Game Center carries no more than this.
            #expect(data.count < 65_536)
            let arrived = try FarLetter(data: data)
            #expect(arrived.game == letter.game)
            #expect(arrived.entries == letter.entries)
            #expect(arrived.sentAt == Date(timeIntervalSince1970: 1_000))
            #expect(try FarLetter(data: data, known: letter).game == letter.game)
        }
        #expect(letter.table(named: ["Alice", "Bob"]).game == letter.game)
    }

    @Test func whatTheRulesForbidIsRefused() throws {
        let letter = FarLetter(setup: setup)
        let good = try String(decoding: letter.data(sentAt: .now), as: UTF8.self)
        func problem(_ text: String) -> FarLetter.Problem? {
            do throws(FarLetter.Problem) {
                _ = try FarLetter(data: Data(text.utf8))
                return nil
            } catch { return error }
        }
        #expect(problem(good) == nil)
        #expect(problem(good.replacingOccurrences(of: "\"version\":1", with: "\"version\":2")) == .tooNew)
        #expect(problem("{\"version\":2,\"letter\":[]}") == .tooNew)
        #expect(problem("letter") == .unreadable)
        #expect(problem(good.replacingOccurrences(of: "\"people\":2", with: "\"people\":9")) == .unreadable)
        // A move out of turn, and a stranger leaving.
        // One that asks a player, or about a color, that isn't there.
        let ask = #"{"move":{"seat":0,"_1":{"ask":{"seat":%s,"_1":{"color":%c,"name":0}}}}}"#
        func asking(_ seat: String, _ color: String) -> String {
            ask.replacingOccurrences(of: "%s", with: seat).replacingOccurrences(of: "%c", with: color)
        }
        #expect(
            problem(good.replacingOccurrences(of: "\"entries\":[]", with: "\"entries\":[\(asking("1", "0"))]")) == nil)
        let bad = [
            #"{"move":{"seat":1,"_1":{"answer":{"_0":"possible"}}}}"#, #"{"left":{"seat":2}}"#,
            #"{"left":{"seat":-1}}"#,
            asking("9", "0"), asking("-1", "0"), asking("0", "0"), asking("1", "999"), asking("1", "-1"),
        ]
        for entry in bad {
            #expect(
                problem(good.replacingOccurrences(of: "\"entries\":[]", with: "\"entries\":[\(entry)]")) == .unreadable)
        }
    }

    @Test func aStandInFinishesForSomeoneWhoLeft() throws {
        var letter = FarLetter(setup: setup)
        try letter.play(move(letter), by: 0)
        letter.leave(0)
        letter.leave(1)
        letter.letBotsMove()
        #expect(letter.game.winner != nil)
        let table = letter.table(named: ["Alice", nil])
        #expect(table.players.map(\.name) == ["Alice’s stand-in", "Player 2’s stand-in", "Ada"])
        #expect(letter.table(named: ["Alice", nil], after: 1).players.map(\.name) == ["Alice", "Player 2", "Ada"])
        #expect(letter.table(named: [], after: 1).game.events.count == 1)
    }

    /// Letters in progress would change under their players if this did, so `FarLetter.version`
    /// must go up with it.
    @Test func versionOneNeverChanges() throws {
        var letter = FarLetter(setup: .init(seed: 11, people: 2, bots: 1, level: .clerk))
        letter.leave(0)
        letter.leave(1)
        letter.letBotsMove()
        #expect(FarLetter.version == 1)
        #expect(letter.entries.count == 37)
        #expect(letter.game.winner == 2)
    }
}

@MainActor
@Suite struct FarDeskTests {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    private let server = StandInServer()
    private let clock = Clock()

    private func desk(_ name: String, outbox: [String: Data] = [:]) -> FarDesk {
        FarDesk(service: server.account(name), outbox: outbox, now: { [clock] in clock.now })
    }

    private func setup(people: Int, bots: Int, seed: UInt64 = 5) -> FarLetter.Setup {
        FarLetter.Setup(seed: seed, people: people, bots: bots, level: .clerk)
    }

    /// Makes one sensible move if it is this desk's turn.
    @discardableResult
    private func moveOnce(_ desk: FarDesk, _ id: String) async throws -> Bool {
        await desk.refresh()
        guard desk.state(of: id) == .yours else { return false }
        let letter = try #require(desk.letter(id))
        let seat = try #require(desk.seat(in: id))
        var rng = SeededRNG(seed: UInt64(letter.entries.count))
        let move = try #require(Bot(level: .clerk).move(letter.game.observation(for: seat), rng: &rng))
        #expect(desk.play(move, in: id))
        await desk.refresh()
        return true
    }

    private func isSolved(_ desk: FarDesk, _ id: String) -> Bool { desk.letter(id)?.game.winner != nil }

    @Test(arguments: [(2, 1), (2, 3), (3, 0), (4, 1), (5, 0)]) func aLetterPlaysToItsEnd(people: Int, bots: Int)
        async throws
    {
        let desks = ["Alice", "Bob", "Carol", "Dan", "Erin"].prefix(people).map { desk($0) }
        let id = try #require(await desks[0].begin(setup(people: people, bots: bots), inviting: []))
        var rounds = 0
        while !desks.allSatisfy({ isSolved($0, id) }), rounds < 300 {
            for desk in desks { try await moveOnce(desk, id) }
            rounds += 1
        }
        let games = desks.map { $0.letter(id)?.game }
        #expect(games.allSatisfy { $0 != nil && $0 == games[0] })
        #expect(server.matches[id]?.isOver == true)
        #expect(desks.allSatisfy { $0.rows.first?.isOver == true })
        await desks[0].leave(id)
        await desks[0].refresh()
        #expect(desks[0].rows.isEmpty)
        #expect(desks[1].rows.count == 1)
    }

    @Test func onlyThePlayerToMoveMayMove() async throws {
        let alice = desk("Alice")
        let bob = desk("Bob")
        let id = try #require(await alice.begin(setup(people: 2, bots: 1), inviting: []))
        #expect(alice.state(of: id) == .yours)
        #expect(!alice.play(.answer(.possible), in: id))
        #expect(!alice.play(.ask(seat: 0, Guess(color: 0, name: 0)), in: id))
        await bob.refresh()
        #expect(bob.state(of: id) == .waiting(for: "Alice"))
        #expect(!bob.play(.ask(seat: 0, Guess(color: 0, name: 0)), in: id))
        #expect(alice.play(.ask(seat: 1, Guess(color: 0, name: 0)), in: id))
        await alice.refresh()
        #expect(alice.state(of: id) == .waiting(for: "Bob"))
        await bob.refresh()
        #expect(bob.state(of: id) == .yours)
        #expect(bob.turnsWaiting == 1)
    }

    @Test func aMoveMadeWithNoConnectionIsSentLater() async throws {
        let alice = desk("Alice")
        let bob = desk("Bob")
        let id = try #require(await alice.begin(setup(people: 2, bots: 1), inviting: []))
        server.account("Alice").isConnected = false
        var kept: [String: Data] = [:]
        let away = FarDesk(service: server.account("Alice"), now: { [clock] in clock.now }, keep: { kept = $0 })
        server.account("Alice").isConnected = true
        await away.refresh()
        server.account("Alice").isConnected = false
        #expect(away.play(.ask(seat: 1, Guess(color: 0, name: 0)), in: id))
        await away.refresh()
        #expect(away.state(of: id) == .unsent)
        #expect(kept[id] != nil)
        await bob.refresh()
        #expect(bob.state(of: id) == .waiting(for: "Alice"))
        // The app is closed and opened again, now with a connection.
        server.account("Alice").isConnected = true
        let later = desk("Alice", outbox: kept)
        await later.refresh()
        #expect(later.state(of: id) == .waiting(for: "Bob"))
        await bob.refresh()
        #expect(bob.state(of: id) == .yours)
    }

    @Test(arguments: [true, false]) func someoneWhoGivesUpGetsAStandIn(quitsInTurn: Bool) async throws {
        let desks = ["Alice", "Bob", "Carol"].map { desk($0) }
        let id = try #require(await desks[0].begin(setup(people: 3, bots: 0), inviting: []))
        let quitter = quitsInTurn ? 0 : 1
        for desk in desks { await desk.refresh() }
        await desks[quitter].leave(id)
        #expect(desks[quitter].rows.isEmpty)
        let rest = desks.indices.filter { $0 != quitter }.map { desks[$0] }
        var rounds = 0
        while !rest.allSatisfy({ isSolved($0, id) }), rounds < 300 {
            for desk in rest { try await moveOnce(desk, id) }
            rounds += 1
        }
        #expect(rest.allSatisfy { isSolved($0, id) })
        #expect(rest[0].letter(id)?.departed == [quitter])
    }

    @Test func someoneWhoRunsOutOfTimeGetsAStandIn() async throws {
        let desks = ["Alice", "Bob", "Carol"].map { desk($0) }
        let id = try #require(await desks[0].begin(setup(people: 3, bots: 0), inviting: []))
        #expect(desks[0].play(.ask(seat: 1, Guess(color: 0, name: 0)), in: id))
        await desks[0].refresh()
        // The service is confused for a moment, and nobody is taken for gone.
        server.timeOut(id)
        await desks[2].refresh()
        #expect(desks[2].letter(id)?.departed == [])
        clock.now += FarDesk.patience
        await desks[2].refresh()
        #expect(desks[2].letter(id)?.departed == [1])
        var rounds = 0
        while !isSolved(desks[0], id) || !isSolved(desks[2], id), rounds < 300 {
            for desk in [desks[0], desks[2]] { try await moveOnce(desk, id) }
            rounds += 1
        }
        #expect(isSolved(desks[0], id) && isSolved(desks[2], id))
    }

    @Test func whenEveryoneElseLeavesTheLetterGoesOnWithStandIns() async throws {
        let alice = desk("Alice")
        let bob = desk("Bob")
        let id = try #require(await alice.begin(setup(people: 2, bots: 1), inviting: []))
        await bob.refresh()
        await bob.leave(id)
        var rounds = 0
        while !isSolved(alice, id), rounds < 100 {
            try await moveOnce(alice, id)
            rounds += 1
        }
        #expect(isSolved(alice, id))
        #expect(server.matches[id]?.isOver == true)
    }

    @Test func automaticPlayersFinishALetter() async throws {
        server.addAutomaticPlayer("Bob")
        server.addAutomaticPlayer("Carol")
        let alice = desk("Alice")
        let id = try #require(await alice.begin(setup(people: 3, bots: 0), inviting: []))
        for _ in 0..<1_000 where !isSolved(alice, id) {
            if try await !moveOnce(alice, id) { try await Task.sleep(for: .milliseconds(5)) }
        }
        #expect(isSolved(alice, id))
    }

    @Test func aLetterFromALaterVersionWaits() async throws {
        let alice = desk("Alice")
        let bob = desk("Bob")
        let id = try #require(await alice.begin(setup(people: 2, bots: 1), inviting: []))
        server.matches[id]?.data = Data(#"{"version":99}"#.utf8)
        server.matches[id]?.turn = 1
        await bob.refresh()
        #expect(bob.state(of: id) == .tooNew)
        #expect(bob.rows.first?.canOpen == false)
        #expect(server.matches[id]?.data == Data(#"{"version":99}"#.utf8))
    }

    @Test func signedOutThereIsNothingToShow() async {
        let alice = desk("Alice")
        server.account("Alice").isOpen = false
        await alice.refresh()
        #expect(!alice.isOpen)
        #expect(alice.rows.isEmpty)
    }
}
