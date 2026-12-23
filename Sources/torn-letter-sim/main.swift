import ColorBook
import Foundation
import TornLetterBots
import TornLetterCore

// Plays letters between bots and prints how they went.
//   torn-letter-sim [letters]          one row for each table size and set of bots
//   torn-letter-sim deal <seats> <seed>  prints one letter, answer included

let pool = Dealer.pool(from: .ridgway1912)
let arguments = Array(CommandLine.arguments.dropFirst())

func printLetter(seats: Int, seed: UInt64) {
    let letter = Dealer.deal(pool: pool, seats: seats, seed: seed)
    for row in stride(from: 0, to: Board.size, by: Board.columns) {
        print(letter.board.colors[row..<(row + Board.columns)].map(\.srgb.hex).joined(separator: " "))
    }
    print(letter.board.names.map { "\($0.root) (\($0.kind.word))" }.joined(separator: ", "))
    print("Color scraps in play:")
    for scrap in letter.catalogue.colors { print("  \(scrap.fact.text): \(scrap.allows.count)") }
    print("Name scraps in play:")
    for scrap in letter.catalogue.names { print("  \(scrap.fact.text): \(scrap.allows.count)") }
    for seat in letter.seats {
        print("Player \(seat + 1): \(letter.colorScrap(seat).fact.text); \(letter.nameScrap(seat).fact.text)")
    }
    print("Answer: color \(letter.answerColor + 1), \(letter.board.names[letter.answerName].fullName)")
}

func report(_ label: String, seats: Int, letters: Int, levels: (Int) -> [BotLevel]) {
    var wins = [Int](repeating: 0, count: seats)
    var winsByLevel: [BotLevel: Int] = [:]
    var rounds: [Int] = []
    var questions = 0
    var wrongCalls = 0
    for index in 0..<letters {
        let letter = Dealer.deal(pool: pool, seats: seats, seed: UInt64(index + 100_000 * seats))
        let table = levels(index)
        guard let result = Match.play(letter: letter, levels: table, seed: UInt64(index)) else {
            print("letter \(index) did not finish")
            exit(1)
        }
        wins[result.winner] += 1
        winsByLevel[table[result.winner], default: 0] += 1
        questions += result.questions
        wrongCalls += result.wrongCalls
        rounds.append(result.rounds)
    }
    rounds.sort()
    let byLevel = BotLevel.allCases.map { "\($0.rawValue) \(winsByLevel[$0] ?? 0)" }.joined(separator: ", ")
    print(
        "\(seats) players, \(label): rounds median \(rounds[letters / 2]), 90% \(rounds[letters * 9 / 10]),",
        "most \(rounds[letters - 1]); questions \(questions / letters);",
        "wrong calls per 100 letters \(wrongCalls * 100 / letters); wins by seat \(wins); wins by level: \(byLevel)")
}

if arguments.first == "deal" {
    printLetter(
        seats: arguments.dropFirst().first.flatMap { Int($0) } ?? 3,
        seed: arguments.dropFirst(2).first.flatMap { UInt64($0) } ?? 1)
} else {
    let letters = max(arguments.first.flatMap { Int($0) } ?? 100, 1)
    for seats in Dealer.seatCounts {
        for level in BotLevel.allCases {
            report("all \(level.rawValue)", seats: seats, letters: letters) { _ in
                Array(repeating: level, count: seats)
            }
        }
        report("mixed", seats: seats, letters: letters) { index in
            (0..<seats).map { BotLevel.allCases[($0 + index) % BotLevel.allCases.count] }
        }
    }
}
