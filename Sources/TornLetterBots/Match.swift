import ColorBook
import TornLetterCore

/// How a game between bots went.
public struct MatchResult: Hashable, Sendable {
    public let winner: Int
    public let questions: Int
    public let wrongCalls: Int
    /// Turns begun, divided by players and rounded up.
    public let rounds: Int
    public let game: Game
}

public enum Match {
    /// Plays one letter to the end. Every question or call teaches the table something new, so
    /// a letter always ends.
    public static func play(letter: Letter, levels: [BotLevel], firstSeat: Int = 0, seed: UInt64) -> MatchResult? {
        precondition(levels.count == letter.seatCount, "each seat needs a player")
        var game = Game(letter: letter, firstSeat: firstSeat)
        var rng = SeededRNG(seed: seed)
        while let seat = game.activeSeat {
            guard let move = Bot(level: levels[seat]).move(game.observation(for: seat), rng: &rng),
                (try? game.play(move, by: seat)) != nil
            else { return nil }
        }
        guard let winner = game.winner else { return nil }
        var questions = 0
        var calls = 0
        var turns = 0
        for event in game.events {
            switch event {
            case .asked(_, _, _, let owed):
                questions += 1
                if !owed { turns += 1 }
            case .called:
                calls += 1
                turns += 1
            default: break
            }
        }
        let seats = letter.seatCount
        return MatchResult(
            winner: winner, questions: questions, wrongCalls: calls - 1, rounds: (turns + seats - 1) / seats, game: game
        )
    }
}
