/// A set of positions on the board (color cells or names), stored as bits so that dealing and
/// the bots can test millions of combinations quickly.
public struct CellSet: Hashable, Sendable, Codable, Sequence {
    public private(set) var bits: UInt32

    public init(bits: UInt32 = 0) { self.bits = bits }

    public init(_ cells: some Sequence<Int>) {
        bits = 0
        for cell in cells { insert(cell) }
    }

    /// The first `count` positions.
    public static func all(_ count: Int) -> CellSet {
        precondition((0...32).contains(count), "a board holds at most 32 cells")
        return CellSet(bits: count == 32 ? .max : (UInt32(1) << UInt32(count)) - 1)
    }

    public var count: Int { bits.nonzeroBitCount }
    public var isEmpty: Bool { bits == 0 }
    /// The lowest position in the set.
    public var first: Int? { bits == 0 ? nil : bits.trailingZeroBitCount }
    /// The only position in the set, or nil when there are none or several.
    public var single: Int? { count == 1 ? first : nil }

    public func contains(_ cell: Int) -> Bool { bits & (UInt32(1) << UInt32(cell)) != 0 }
    public mutating func insert(_ cell: Int) { bits |= UInt32(1) << UInt32(cell) }

    public func intersection(_ other: CellSet) -> CellSet { CellSet(bits: bits & other.bits) }
    public func union(_ other: CellSet) -> CellSet { CellSet(bits: bits | other.bits) }
    public func subtracting(_ other: CellSet) -> CellSet { CellSet(bits: bits & ~other.bits) }
    public func isSubset(of other: CellSet) -> Bool { bits & ~other.bits == 0 }
    public func isDisjoint(with other: CellSet) -> Bool { bits & other.bits == 0 }

    public struct Iterator: IteratorProtocol {
        var bits: UInt32
        public mutating func next() -> Int? {
            guard bits != 0 else { return nil }
            let cell = bits.trailingZeroBitCount
            bits &= bits - 1
            return cell
        }
    }

    public func makeIterator() -> Iterator { Iterator(bits: bits) }
}
