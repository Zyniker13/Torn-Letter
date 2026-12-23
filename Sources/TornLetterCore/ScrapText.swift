import ColorBook

extension ColorFact {
    /// The words on the scrap.
    public var text: String {
        switch self {
        case .lightest(let count): "one of the \(count) lightest colors"
        case .darkest(let count): "one of the \(count) darkest colors"
        case .middling(let count): "not one of the \(count) lightest or the \(count) darkest"
        case .extreme(let count): "one of the \(count) lightest or the \(count) darkest"
        case .boldest(let count): "one of the \(count) boldest colors"
        case .softest(let count): "one of the \(count) softest colors"
        case .hues(let hues): list(hues.map { "\(article($0.rawValue)) \($0.rawValue)" }, "or")
        }
    }
}

extension NameKind {
    /// "a plant", "a chemist's color", and so on.
    public var phrase: String {
        switch self {
        case .plant: "a plant"
        case .animal: "an animal"
        case .food: "a food"
        case .mineral: "a mineral"
        case .chemist: "a chemical"
        case .place: "a place"
        case .person: "a person"
        case .thing: "a thing"
        }
    }

    /// One word for tight spaces.
    public var word: String {
        switch self {
        case .chemist: "chemical"
        default: rawValue
        }
    }
}

extension NameFact {
    /// The words on the scrap.
    public var text: String {
        switch self {
        case .kinds(let kinds): "named after \(list(kinds.map(\.phrase), "or"))"
        case .notKinds(let kinds): "not named after \(list(kinds.map(\.phrase), "or"))"
        case .startsThrough("A"): "starting with the letter A"
        case .startsThrough(let letter): "starting with a letter from A to \(letter)"
        case .startsAfter(let letter): "starting with a letter after \(letter)"
        case .lettersAtMost(let count): "a name of \(count) letters or fewer"
        case .lettersMoreThan(let count): "a name of more than \(count) letters"
        case .doubledLetter: "a name with a doubled letter"
        case .noDoubledLetter: "a name with no doubled letter"
        case .endsInVowel: "a name ending in A, E, I, O, or U"
        case .endsInConsonant: "a name not ending in A, E, I, O, or U"
        case .contains(let letter): "a name with \(letterArticle(letter)) \(letter) in it"
        case .lacks(let letter): "a name without \(letterArticle(letter)) \(letter)"
        }
    }
}

/// "a", "a or b", "a, b, or c".
func list(_ items: [String], _ conjunction: String) -> String {
    switch items.count {
    case 0: return ""
    case 1: return items[0]
    case 2: return "\(items[0]) \(conjunction) \(items[1])"
    default: return items.dropLast().joined(separator: ", ") + ", \(conjunction) \(items[items.count - 1])"
    }
}

private func article(_ word: String) -> String {
    word.first.map { "aeiou".contains($0) } == true ? "an" : "a"
}

/// Letters are read by their names: "an R", "an E", but "a B".
private func letterArticle(_ letter: String) -> String {
    "AEFHILMNORSX".contains(letter) ? "an" : "a"
}
