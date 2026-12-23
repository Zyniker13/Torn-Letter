import ColorBook
import Testing
import TornLetterCore

@testable import TornLetterBots

private let pool = Dealer.pool(from: .ridgway1912)

@Suite struct BotTests {
    @Test(arguments: BotLevel.allCases, Dealer.seatCounts)
    func everyLetterIsSolvedWithTheRightAnswer(level: BotLevel, seats: Int) throws {
        for seed in 0..<(level == .scholar ? 3 : 12) {
            let letter = Dealer.deal(pool: pool, seats: seats, seed: UInt64(seed))
            let result = try #require(
                Match.play(letter: letter, levels: Array(repeating: level, count: seats), seed: UInt64(seed)))
            guard case .solved(_, let guess) = result.game.phase else {
                Issue.record("the letter was not solved")
                continue
            }
            #expect(guess == Guess(color: letter.answerColor, name: letter.answerName))
        }
    }

    @Test func theSameSeedPlaysTheSameGame() {
        let letter = Dealer.deal(pool: pool, seats: 4, seed: 11)
        let levels: [BotLevel] = [.apprentice, .clerk, .scholar, .apprentice]
        #expect(
            Match.play(letter: letter, levels: levels, seed: 5) == Match.play(letter: letter, levels: levels, seed: 5))
    }

    @Test func eachLevelBeatsTheOneBelow() {
        for (stronger, weaker) in [(BotLevel.clerk, BotLevel.apprentice), (.scholar, .clerk)] {
            var wins = 0
            for seed in 0..<40 {
                let letter = Dealer.deal(pool: pool, seats: 3, seed: UInt64(500 + seed))
                var levels = [weaker, weaker, weaker]
                levels[seed % 3] = stronger
                if Match.play(letter: letter, levels: levels, seed: UInt64(seed))?.winner == seed % 3 { wins += 1 }
            }
            // An even match would win about 13 of 40.
            #expect(wins >= 24, "\(stronger) won \(wins) of 40 against two \(weaker)s")
        }
    }

    /// Before anyone has spoken, the exact count must match one made by brute force.
    @Test func exactDeductionMatchesACountByHand() throws {
        let letter = Dealer.deal(pool: pool, seats: 3, seed: 4)
        let view = Game(letter: letter).observation(for: 0)
        let scraps = view.catalogue.colors
        let suspects = view.rivals.map { rival in
            Suspects(rival: rival, sets: scraps.map(\.allows), weights: scraps.map { Double($0.weight) })
        }
        let result = Deduction.exact(own: view.ownColorScrap.allows, suspects: suspects, cells: Board.size)
        var weights = [Double](repeating: 0, count: Board.size)
        for first in scraps {
            for second in scraps {
                if let cell = Dealer.soundAnswer([view.ownColorScrap.allows, first.allows, second.allows]) {
                    weights[cell] += Double(first.weight) * Double(second.weight)
                }
            }
        }
        let total = weights.reduce(0, +)
        for cell in weights.indices { #expect(abs(result.answer[cell] - weights[cell] / total) < 1e-9) }
    }

    /// A bot is handed an observation, never the letter. Its certainty must still never exclude
    /// the truth, whatever has been said.
    @Test func reasoningNeverRulesOutTheTruth() throws {
        for seed in 0..<10 {
            let letter = Dealer.deal(pool: pool, seats: 3, seed: UInt64(seed))
            var game = Game(letter: letter)
            var rng = SeededRNG(seed: UInt64(seed))
            while let seat = game.activeSeat {
                for viewer in letter.seats {
                    let view = game.observation(for: viewer)
                    #expect(view.openColors.contains(letter.answerColor))
                    #expect(view.openNames.contains(letter.answerName))
                    for rival in view.rivals {
                        #expect(view.records[rival].fitsColor(letter.colorScrap(rival).allows))
                        #expect(view.records[rival].fitsName(letter.nameScrap(rival).allows))
                    }
                }
                let move = try #require(Bot(level: .clerk).move(game.observation(for: seat), rng: &rng))
                try game.play(move, by: seat)
            }
        }
    }
}
