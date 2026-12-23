import ColorBook
import Testing

@testable import TornLetterCore

let testPool = Dealer.pool(from: .ridgway1912)

@Suite struct DealerTests {
    @Test func poolIsLargeEnoughForVariety() {
        #expect(testPool.count > 300)
        #expect(testPool.allSatisfy { $0.root.count <= Dealer.longestName && !$0.point.isNearGray })
    }

    @Test(arguments: Dealer.seatCounts)
    func everyLetterHasOneAnswerAndNoIdleScrap(seats: Int) {
        for seed in 0..<40 {
            let letter = Dealer.deal(pool: testPool, seats: seats, seed: UInt64(seed))
            #expect(letter.seatCount == seats)
            #expect(Dealer.soundAnswer(letter.seats.map { letter.colorScrap($0).allows }) == letter.answerColor)
            #expect(Dealer.soundAnswer(letter.seats.map { letter.nameScrap($0).allows }) == letter.answerName)
            #expect(letter.board.trueName(ofColor: letter.answerColor) == letter.answerName)
        }
    }

    @Test func colorsOnABoardCanBeToldApart() {
        for seed in 0..<40 {
            let board = Dealer.deal(pool: testPool, seats: 3, seed: UInt64(seed)).board
            #expect(board.colors.count == Board.size)
            #expect(Set(board.names.map(\.root)).count == Board.size)
            for (index, color) in board.colors.enumerated() {
                for other in board.colors[..<index] {
                    #expect(color.point.distance(to: other.point) >= Dealer.leastDistance)
                }
            }
        }
    }

    @Test func boardIsLaidOutInOrder() {
        let board = Dealer.deal(pool: testPool, seats: 4, seed: 9).board
        #expect(board.names.map(\.root) == board.names.map(\.root).sorted())
        for row in stride(from: 0, to: Board.size, by: Board.columns) {
            let lightness = board.colors[row..<(row + Board.columns)].map(\.point.lightness)
            #expect(lightness == lightness.sorted())
        }
    }

    /// Saved seeds and the daily letter depend on this. If it fails, dealing has changed: keep
    /// the old rules for old letters, or accept that shared seeds now deal differently.
    @Test func dealingNeverChanges() {
        #expect(Self.fingerprint(seats: 3, seed: 1) == "dahlia-carmine 10-17-5-27-19-33")
        #expect(Self.fingerprint(seats: 4, seed: 2) == "martius-yellow 0-22-8-28-6-1-23-14")
        #expect(Self.fingerprint(seats: 5, seed: 3) == "guinea-green 24-18-11-33-1-15-6-21-25-29")
    }

    static func fingerprint(seats: Int, seed: UInt64) -> String {
        let letter = Dealer.deal(pool: testPool, seats: seats, seed: seed)
        let scraps = letter.seats.flatMap { [letter.colorScraps[$0], letter.nameScraps[$0]] }
        return letter.board.names[letter.answerName].entryID + " " + scraps.map(String.init).joined(separator: "-")
    }
}
