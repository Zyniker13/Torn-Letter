import ColorBook

/// One color on the board.
public struct BoardColor: Hashable, Sendable, Codable {
    /// The name book entry it came from.
    public let entryID: String
    public let srgb: SRGB
    public let point: ColorPoint

    public init(entryID: String, srgb: SRGB, point: ColorPoint) {
        self.entryID = entryID
        self.srgb = srgb
        self.point = point
    }
}

/// One name on the board, without its color word: "Peacock", not "Peacock Blue".
public struct BoardName: Hashable, Sendable, Codable {
    public let entryID: String
    public let root: String
    /// The name as the book prints it, shown only when the letter is solved.
    public let fullName: String
    public let kind: NameKind

    public init(entryID: String, root: String, fullName: String, kind: NameKind) {
        self.entryID = entryID
        self.root = root
        self.fullName = fullName
        self.kind = kind
    }

    /// The letters alone, in lower case, without accents, spaces, hyphens, or apostrophes.
    var letters: [Character] {
        root.lowercased().compactMap { character in
            if let plain = Self.plain[character] { return plain }
            return ("a"..."z").contains(character) ? character : nil
        }
    }

    public var letterCount: Int { letters.count }

    private static let plain: [Character: Character] = [
        "à": "a", "á": "a", "â": "a", "ä": "a", "ç": "c", "è": "e", "é": "e", "ê": "e", "ë": "e",
        "í": "i", "î": "i", "ï": "i", "ñ": "n", "ó": "o", "ô": "o", "ö": "o", "ú": "u", "û": "u", "ü": "u",
    ]
}

/// The colors and names on the table. Every name truly belongs to one of the colors, but the
/// table doesn't show which.
public struct Board: Hashable, Sendable, Codable {
    public static let size = 24
    public static let columns = 6

    public let colors: [BoardColor]
    public let names: [BoardName]

    public init(colors: [BoardColor], names: [BoardName]) {
        precondition(colors.count == names.count, "every color has one name")
        self.colors = colors
        self.names = names
    }

    /// The position of the name that belongs to a color.
    public func trueName(ofColor color: Int) -> Int? {
        names.firstIndex { $0.entryID == colors[color].entryID }
    }
}
