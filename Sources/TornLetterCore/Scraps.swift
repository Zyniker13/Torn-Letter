import ColorBook

/// A true statement about the letter's color. Each one is worded so that a person can check it
/// against the board, and the app can show exactly which colors it allows.
public enum ColorFact: Hashable, Sendable, Codable {
    case lightest(Int)
    case darkest(Int)
    /// Not one of this many lightest or this many darkest.
    case middling(Int)
    case extreme(Int)
    case boldest(Int)
    case softest(Int)
    /// Neighboring stretches of the color wheel.
    case hues([HueWord])

    enum Family: Int { case lightness, boldness, hue }

    var family: Family {
        switch self {
        case .lightest, .darkest, .middling, .extreme: .lightness
        case .boldest, .softest: .boldness
        case .hues: .hue
        }
    }
}

/// A true statement about the letter's name.
public enum NameFact: Hashable, Sendable, Codable {
    case kinds([NameKind])
    case notKinds([NameKind])
    /// Starts with A up to and including this letter.
    case startsThrough(String)
    case startsAfter(String)
    case lettersAtMost(Int)
    case lettersMoreThan(Int)
    case doubledLetter
    case noDoubledLetter
    case endsInVowel
    case endsInConsonant
    case contains(String)
    case lacks(String)

    enum Family: Int { case kind, start, length, spelling }

    var family: Family {
        switch self {
        case .kinds, .notKinds: .kind
        case .startsThrough, .startsAfter: .start
        case .lettersAtMost, .lettersMoreThan: .length
        case .doubledLetter, .noDoubledLetter, .endsInVowel, .endsInConsonant, .contains, .lacks: .spelling
        }
    }
}

/// A fact together with the board positions it allows.
public struct Scrap<Fact: Hashable & Sendable & Codable>: Hashable, Sendable, Codable {
    public let fact: Fact
    public let allows: CellSet
    /// How often the dealer picks this scrap, in millionths. Each family of facts is equally
    /// likely, however many facts it holds, so letters don't all turn out to be about one thing.
    public let weight: Int

    public init(fact: Fact, allows: CellSet, weight: Int) {
        self.fact = fact
        self.allows = allows
        self.weight = weight
    }
}

public typealias ColorScrap = Scrap<ColorFact>
public typealias NameScrap = Scrap<NameFact>

/// Every scrap that could belong to a letter on one board. All players may read it: working out
/// which scraps a rival could still hold is the heart of the game.
public struct ScrapCatalogue: Hashable, Sendable, Codable {
    public let colors: [ColorScrap]
    public let names: [NameScrap]

    /// A scrap allows at least this share and at most that share of the board, in percent.
    static let share = 20...67

    public init(board: Board) {
        colors = Self.weigh(Self.colorFacts(board), count: board.colors.count) { $0.family.rawValue }
        names = Self.weigh(Self.nameFacts(board), count: board.names.count) { $0.family.rawValue }
    }

    // MARK: - Colors

    /// The smallest gap in lightness or boldness that may separate "in" from "out", in
    /// ten-thousandths. Closer calls than this are left out, so no scrap turns on a difference
    /// nobody could see.
    static let visibleGap = 80

    private static func colorFacts(_ board: Board) -> [(ColorFact, CellSet)] {
        let points = board.colors.map(\.point)
        let count = points.count
        let light = Ranking(points.map(\.lightness))
        let bold = Ranking(points.map(\.chroma))
        var facts: [(ColorFact, CellSet)] = []
        for size in light.cuts {
            let cells = light.top(size)
            facts.append((.lightest(size), cells))
            facts.append((.darkest(count - size), CellSet.all(count).subtracting(cells)))
        }
        for size in bold.cuts {
            let cells = bold.top(size)
            facts.append((.boldest(size), cells))
            facts.append((.softest(count - size), CellSet.all(count).subtracting(cells)))
        }
        let quarter = count / 4
        if light.isClear(quarter), light.isClear(count - quarter) {
            let ends = light.top(quarter).union(CellSet.all(count).subtracting(light.top(count - quarter)))
            facts.append((.middling(quarter), CellSet.all(count).subtracting(ends)))
            facts.append((.extreme(quarter), ends))
        }
        let wheel = HueWord.allCases
        for length in 2...4 {
            for start in wheel.indices {
                let hues = (0..<length).map { wheel[(start + $0) % wheel.count] }
                facts.append((.hues(hues), CellSet(points.indices.filter { hues.contains(points[$0].hueWord) })))
            }
        }
        return facts
    }

    /// The board's cells in order of one measurement.
    private struct Ranking {
        let values: [Int]
        /// Cells from the smallest value to the largest.
        let order: [Int]

        init(_ values: [Int]) {
            self.values = values
            order = values.indices.sorted { (values[$0], $0) < (values[$1], $1) }
        }

        /// Sizes for "one of the ... lightest": near a third, a half, and two thirds of the
        /// board, moved by up to one cell to the widest gap, so that nobody has to split hairs.
        var cuts: [Int] {
            let count = order.count
            return [count / 2, count / 3, count - count / 3].compactMap { middle in
                [middle, middle - 1, middle + 1].max { gap($0) < gap($1) }.flatMap { isClear($0) ? $0 : nil }
            }
        }

        func top(_ size: Int) -> CellSet { CellSet(order.suffix(size)) }

        func isClear(_ size: Int) -> Bool { gap(size) >= visibleGap }

        /// The step between the smallest value in the top `size` cells and the next one down.
        private func gap(_ size: Int) -> Int {
            let edge = order.count - size
            return values[order[edge]] - values[order[edge - 1]]
        }
    }

    // MARK: - Names

    private static let kindGroups: [[NameKind]] = [
        [.plant, .animal], [.plant, .food], [.animal, .food], [.animal, .mineral], [.mineral, .chemist],
        [.food, .thing], [.person, .thing], [.chemist, .thing], [.place, .person], [.place, .mineral],
        [.plant, .place], [.person, .chemist], [.plant, .animal, .food], [.mineral, .chemist, .thing],
    ]
    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u"]

    private static func nameFacts(_ board: Board) -> [(NameFact, CellSet)] {
        let names = board.names
        let letters = names.map(\.letters)
        var facts: [(NameFact, CellSet)] = []
        /// Adds a fact and its opposite.
        func pair(_ yes: NameFact, _ no: NameFact, where test: (Int) -> Bool) {
            let allowed = CellSet(names.indices.filter(test))
            facts.append((yes, allowed))
            facts.append((no, CellSet.all(names.count).subtracting(allowed)))
        }

        for kinds in kindGroups { pair(.kinds(kinds), .notKinds(kinds)) { kinds.contains(names[$0].kind) } }
        for cut in cuts(letters.compactMap(\.first)) {
            let letter = String(cut).uppercased()
            pair(.startsThrough(letter), .startsAfter(letter)) { (letters[$0].first ?? "z") <= cut }
        }
        for cut in cuts(letters.map(\.count)) {
            pair(.lettersAtMost(cut), .lettersMoreThan(cut)) { letters[$0].count <= cut }
        }
        pair(.doubledLetter, .noDoubledLetter) { cell in
            zip(letters[cell], letters[cell].dropFirst()).contains { $0 == $1 }
        }
        pair(.endsInVowel, .endsInConsonant) { letters[$0].last.map(vowels.contains) ?? false }
        for letter in "aeilnorst" {
            pair(.contains(String(letter).uppercased()), .lacks(String(letter).uppercased())) {
                letters[$0].contains(letter)
            }
        }
        return facts
    }

    /// The values that come closest to splitting a list in half, one third in, and two thirds in.
    /// Each splits it into "up to and including" and "after".
    static func cuts<Value: Comparable & Hashable>(_ values: [Value]) -> [Value] {
        let choices = Set(values).sorted().dropLast()
        var picked: [Value] = []
        for sixths in [3, 2, 4] {
            var best: (value: Value, distance: Int)?
            for value in choices {
                let distance = abs(6 * values.count { $0 <= value } - sixths * values.count)
                if distance < best?.distance ?? .max { best = (value, distance) }
            }
            if let value = best?.value, !picked.contains(value) { picked.append(value) }
        }
        return picked
    }

    // MARK: - Weights

    private static func weigh<Fact>(
        _ facts: [(Fact, CellSet)], count: Int, family: (Fact) -> Int
    ) -> [Scrap<Fact>] {
        // Two facts that allow the same cells are one clue in two wordings; keep the first.
        var seen: Set<CellSet> = []
        let usable = facts.filter { _, allowed in
            share.contains(allowed.count * 100 / max(count, 1)) && seen.insert(allowed).inserted
        }
        let sizes = Dictionary(grouping: usable) { family($0.0) }.mapValues(\.count)
        return usable.map { fact, allowed in
            let size = sizes[family(fact)] ?? 1
            return Scrap(fact: fact, allows: allowed, weight: 1_000_000 / max(size, 1))
        }
    }
}
