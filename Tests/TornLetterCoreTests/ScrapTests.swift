import ColorBook
import Testing

@testable import TornLetterCore

@Suite struct ScrapTests {
    static let boards = (0..<30).map { Dealer.deal(pool: testPool, seats: 3, seed: UInt64($0)).board }

    @Test func everyScrapSaysWhatItAllows() {
        for board in Self.boards {
            let catalogue = ScrapCatalogue(board: board)
            let points = board.colors.map(\.point)
            let gap = ScrapCatalogue.visibleGap
            for scrap in catalogue.colors {
                let inside = scrap.allows.map { points[$0] }
                let outside = points.indices.filter { !scrap.allows.contains($0) }.map { points[$0] }
                switch scrap.fact {
                case .lightest(let count):
                    #expect(inside.count == count)
                    #expect(inside.map(\.lightness).min()! >= outside.map(\.lightness).max()! + gap)
                case .darkest(let count):
                    #expect(inside.count == count)
                    #expect(inside.map(\.lightness).max()! + gap <= outside.map(\.lightness).min()!)
                case .boldest(let count):
                    #expect(inside.count == count)
                    #expect(inside.map(\.chroma).min()! >= outside.map(\.chroma).max()! + gap)
                case .softest(let count):
                    #expect(inside.count == count)
                    #expect(inside.map(\.chroma).max()! + gap <= outside.map(\.chroma).min()!)
                case .middling(let count):
                    #expect(outside.count == 2 * count)
                    #expect(outside.count { $0.lightness > inside.map(\.lightness).max()! } == count)
                case .extreme(let count):
                    #expect(inside.count == 2 * count)
                    #expect(inside.count { $0.lightness > outside.map(\.lightness).max()! } == count)
                case .hues(let hues):
                    #expect(inside.allSatisfy { hues.contains($0.hueWord) })
                    #expect(outside.allSatisfy { !hues.contains($0.hueWord) })
                }
            }
            for scrap in catalogue.names {
                for (cell, name) in board.names.enumerated() {
                    #expect(scrap.allows.contains(cell) == Self.holds(scrap.fact, for: name))
                }
            }
        }
    }

    /// Reads each fact the way a person would, straight from the printed name.
    static func holds(_ fact: NameFact, for name: BoardName) -> Bool {
        let letters = name.root.uppercased().filter { $0.isLetter }.map(String.init)
        switch fact {
        case .kinds(let kinds): return kinds.contains(name.kind)
        case .notKinds(let kinds): return !kinds.contains(name.kind)
        case .startsThrough(let letter): return letters[0] <= letter
        case .startsAfter(let letter): return letters[0] > letter
        case .lettersAtMost(let count): return letters.count <= count
        case .lettersMoreThan(let count): return letters.count > count
        case .doubledLetter: return zip(letters, letters.dropFirst()).contains { $0 == $1 }
        case .noDoubledLetter: return !zip(letters, letters.dropFirst()).contains { $0 == $1 }
        case .endsInVowel: return "AEIOU".contains(letters[letters.count - 1])
        case .endsInConsonant: return !"AEIOU".contains(letters[letters.count - 1])
        case .contains(let letter): return letters.contains(letter)
        case .lacks(let letter): return !letters.contains(letter)
        }
    }

    @Test func scrapsAreUsefulAndDistinct() {
        for board in Self.boards {
            let catalogue = ScrapCatalogue(board: board)
            #expect(catalogue.colors.count >= 15)
            #expect(catalogue.names.count >= 25)
            for sets in [catalogue.colors.map(\.allows), catalogue.names.map(\.allows)] {
                #expect(Set(sets).count == sets.count)
                #expect(sets.allSatisfy { ScrapCatalogue.share.contains($0.count * 100 / Board.size) })
            }
        }
    }

    @Test func wording() {
        #expect(ColorFact.hues([.red, .orange, .yellow]).text == "a red, an orange, or a yellow")
        #expect(ColorFact.hues([.blue, .violet]).text == "a blue or a violet")
        #expect(ColorFact.lightest(9).text == "one of the 9 lightest colors")
        #expect(NameFact.kinds([.plant, .animal, .food]).text == "named after a plant, an animal, or a food")
        #expect(NameFact.contains("R").text == "a name with an R in it")
        #expect(NameFact.lacks("T").text == "a name without a T")
        #expect(NameFact.startsThrough("A").text == "starting with the letter A")
        #expect(NameFact.lettersAtMost(6).text == "a name of 6 letters or fewer")
    }

    @Test func cutsLandNearThirdsAndHalves() {
        #expect(ScrapCatalogue.cuts(Array(1...24)) == [12, 8, 16])
        #expect(ScrapCatalogue.cuts([5, 5, 5]).isEmpty)
        #expect(ScrapCatalogue.cuts([5, 5, 6]) == [5])
    }
}
