import ColorBook

/// A dealt letter: the board, the answer, and the two scraps each player holds.
public struct Letter: Hashable, Sendable, Codable {
    public let board: Board
    public let catalogue: ScrapCatalogue
    /// For each seat, the position in `catalogue.colors` of its color scrap.
    public let colorScraps: [Int]
    /// For each seat, the position in `catalogue.names` of its name scrap.
    public let nameScraps: [Int]

    public var seatCount: Int { colorScraps.count }
    public var seats: Range<Int> { 0..<seatCount }

    public func colorScrap(_ seat: Int) -> ColorScrap { catalogue.colors[colorScraps[seat]] }
    public func nameScrap(_ seat: Int) -> NameScrap { catalogue.names[nameScraps[seat]] }

    /// The one color that every color scrap allows.
    public var answerColor: Int {
        Self.shared(seats.map { colorScrap($0).allows }).first ?? 0
    }

    /// The one name that every name scrap allows. It is that color's real name.
    public var answerName: Int {
        Self.shared(seats.map { nameScrap($0).allows }).first ?? 0
    }

    static func shared(_ sets: [CellSet]) -> CellSet {
        sets.reduce(CellSet(bits: .max)) { $0.intersection($1) }
    }
}

public enum Dealer {
    public static let seatCounts = 3...5

    /// Colors on one board differ by at least this much, in ten-thousandths of OKLab. The name
    /// book calls 400 a comfortable difference side by side.
    static let leastDistance = 450
    /// Colors duller than this have no hue a person could name with confidence.
    static let leastChroma = 300
    /// A hue this close to the border between two hue words, in hundredths of a degree, is left out.
    static let hueMargin = 200
    /// Longer names don't fit on a phone.
    static let longestName = 13

    /// The entries of a book that a board can use.
    public static func pool(from book: NameBook) -> [NamedColor] {
        book.picturable.filter { entry in
            let point = entry.point
            return point.chroma >= leastChroma && entry.root.count <= longestName
                && HueWord(hue: point.hue - hueMargin) == point.hueWord
                && HueWord(hue: point.hue + hueMargin) == point.hueWord
        }
    }

    /// Deals a letter. The same pool, seat count, and seed always give the same letter.
    ///
    /// Scraps are drawn at random until together they fit exactly one color and exactly one
    /// name, the two belong to each other, and no scrap is idle (without any one of them, more
    /// than one answer would be left).
    public static func deal(pool: [NamedColor], seats: Int, seed: UInt64) -> Letter {
        precondition(seatCounts.contains(seats), "a letter is torn between three and five players")
        var rng = SeededRNG(seed: seed)
        while true {
            let board = drawBoard(pool: pool, rng: &rng)
            let catalogue = ScrapCatalogue(board: board)
            // A board that can't be split fairly is dropped after this many draws.
            for _ in 0..<40 {
                guard
                    let colorScraps = draw(catalogue.colors, seats: seats, tries: 400, rng: &rng),
                    let answer = Letter.shared(colorScraps.map { catalogue.colors[$0].allows }).first,
                    let name = board.trueName(ofColor: answer),
                    let nameScraps = draw(catalogue.names, seats: seats, tries: 4_000, rng: &rng, answer: name)
                else { continue }
                return Letter(board: board, catalogue: catalogue, colorScraps: colorScraps, nameScraps: nameScraps)
            }
        }
    }

    /// 24 well-separated colors, laid out like a paint chart: neighbors in hue share a row,
    /// and each row runs from dark to light. Names are in alphabetical order.
    static func drawBoard(pool: [NamedColor], rng: inout SeededRNG) -> Board {
        while true {
            var picked: [NamedColor] = []
            for candidate in rng.shuffled(pool) {
                let clear = picked.allSatisfy {
                    $0.point.distance(to: candidate.point) >= leastDistance && $0.root != candidate.root
                }
                guard clear else { continue }
                picked.append(candidate)
                if picked.count == Board.size { break }
            }
            precondition(picked.count == Board.size, "the name book is too small to fill a board")
            let byHue = picked.sorted { ($0.point.hue, $0.id) < ($1.point.hue, $1.id) }
            let colors = stride(from: 0, to: Board.size, by: Board.columns).flatMap { start in
                byHue[start..<(start + Board.columns)]
                    .sorted { ($0.point.lightness, $0.id) < ($1.point.lightness, $1.id) }
                    .map { BoardColor(entryID: $0.id, srgb: $0.srgb, point: $0.point) }
            }
            let names = picked.sorted { ($0.root, $0.id) < ($1.root, $1.id) }.compactMap { entry in
                entry.kind.map {
                    BoardName(entryID: entry.id, root: entry.root, fullName: entry.name, kind: $0)
                }
            }
            return Board(colors: colors, names: names)
        }
    }

    /// Draws one scrap for each seat, or nil when `tries` hands in a row don't work. With an
    /// `answer`, only a hand that leads to it will do.
    private static func draw<Fact>(
        _ scraps: [Scrap<Fact>], seats: Int, tries: Int, rng: inout SeededRNG, answer: Int? = nil
    ) -> [Int]? {
        guard scraps.count >= seats else { return nil }
        var ladder: [Int] = []
        for scrap in scraps { ladder.append((ladder.last ?? 0) + scrap.weight) }
        guard let total = ladder.last else { return nil }
        let sets = scraps.map(\.allows)
        var hand = [Int](repeating: 0, count: seats)
        var held = [CellSet](repeating: CellSet(), count: seats)
        for _ in 0..<tries {
            var shared = CellSet(bits: .max)
            for seat in 0..<seats {
                let pick = rng.below(total)
                var scrap = 0
                while ladder[scrap] <= pick { scrap += 1 }
                hand[seat] = scrap
                held[seat] = sets[scrap]
                shared = shared.intersection(sets[scrap])
            }
            // Most hands fail here, so the slower check for idle scraps waits until it is needed.
            guard let found = shared.single, answer ?? found == found, soundAnswer(held) != nil else { continue }
            return hand
        }
        return nil
    }

    /// The single cell all the sets share, when there is exactly one and every set is needed.
    public static func soundAnswer(_ sets: [CellSet]) -> Int? {
        guard let answer = Letter.shared(sets).single else { return nil }
        for idle in sets.indices {
            var others = CellSet(bits: .max)
            for index in sets.indices where index != idle { others = others.intersection(sets[index]) }
            if others.count < 2 { return nil }
        }
        return answer
    }
}
