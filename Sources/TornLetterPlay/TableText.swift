import ColorBook
import TornLetterCore

extension LetterTable {
    /// One line of the table's conversation, as the person in `viewer`'s seat reads it. The
    /// screen shows the color itself beside the words; `describingColors` puts it into words.
    public func line(for event: Event, viewer: Int?, describingColors: Bool = false) -> String {
        func who(_ seat: Int) -> String { seat == viewer ? "You" : players[seat].name }
        func verb(_ seat: Int, _ you: String, _ other: String) -> String { seat == viewer ? you : other }
        func color(_ guess: Guess) -> String {
            describingColors ? "the \(game.letter.board.colors[guess.color].point.spokenDescription)" : "this color"
        }
        func name(_ guess: Guess) -> String { game.letter.board.names[guess.name].root }

        switch event {
        case .asked(let asker, let answerer, let guess, _):
            let target = answerer == viewer ? "you" : players[answerer].name
            return "\(who(asker)) \(verb(asker, "ask", "asks")) \(target): "
                + "could it be \(color(guess)), called \(name(guess))?"
        case .answered(let seat, _, .possible):
            return "\(who(seat)) \(verb(seat, "say", "says")) it could be."
        case .answered(let seat, let guess, .notThatColor):
            return "\(who(seat)) \(verb(seat, "seal", "seals")) \(color(guess))."
        case .answered(let seat, let guess, .notThatName):
            return "\(who(seat)) \(verb(seat, "seal", "seals")) the name \(name(guess))."
        case .called(let seat, let guess):
            return "\(who(seat)) \(verb(seat, "call", "calls")) the letter: \(color(guess)), \(name(guess))."
        case .refuted(let seat, _):
            return "\(verb(seat, "Your", players[seat].name + "’s")) call was wrong."
        case .solved(let seat, _):
            return "\(who(seat)) solved the letter."
        }
    }
}

extension Board {
    /// A color in words, with its place among the others: enough to play without seeing it.
    public func description(ofColor cell: Int) -> String {
        let point = colors[cell].point
        let lighter = colors.count { $0.point.lightness > point.lightness }
        let bolder = colors.count { $0.point.chroma > point.chroma }
        var text = "\(point.spokenDescription.capitalizedFirst). \(ordinal(lighter + 1, "lightest")), "
        text += "\(ordinal(bolder + 1, "boldest"))"
        // Pinks, browns, and olives belong to a hue word that people may not expect.
        if point.everydayWord != point.hueWord.rawValue { text += ". Counts as \(point.hueWord.withArticle)" }
        return text
    }

    /// What a name is named after, and how long it is.
    public func description(ofName cell: Int) -> String {
        "Named after \(names[cell].kind.phrase). \(names[cell].letterCount) letters"
    }
}

extension HueWord {
    var withArticle: String { self == .orange ? "an orange" : "a \(rawValue)" }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// "lightest", "2nd lightest", "11th lightest".
func ordinal(_ place: Int, _ word: String) -> String {
    if place == 1 { return word }
    let suffix =
        switch (place % 10, place % 100) {
        case (_, 11...13): "th"
        case (1, _): "st"
        case (2, _): "nd"
        case (3, _): "rd"
        default: "th"
        }
    return "\(place)\(suffix) \(word)"
}
