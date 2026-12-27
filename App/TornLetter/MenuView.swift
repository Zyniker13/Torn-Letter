import SwiftUI
import TornLetterBots
import TornLetterPlay

struct MenuView: View {
    @Bindable var model: GameModel
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case newLetter, online, howToPlay, settings
        var id: String { rawValue }
    }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 26) {
                    title
                    VStack(spacing: 10) {
                        if model.canContinue {
                            button("Continue Letter", "continue", isMain: true) { model.continueLetter() }
                        }
                        button("New Letter", "new-letter", isMain: !model.canContinue) { sheet = .newLetter }
                        button(model.isDailyPlayed ? "Today’s Letter (Played)" : "Today’s Letter", "daily") {
                            model.startDaily()
                        }
                        .disabled(model.isDailyPlayed)
                        button(onlineTitle, "online") { sheet = .online }
                        button("First Lesson", "lesson") { model.startLesson() }
                        button("How to Play", "how-to-play") { sheet = .howToPlay }
                        button("Settings", "settings") { sheet = .settings }
                    }
                    .frame(maxWidth: 340)
                    if model.record.played > 0 {
                        Text("Solved \(model.record.solved) of \(model.record.played) letters").font(.subheadline)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .newLetter: NewLetterView(model: model)
                case .online: FarLettersView(model: model)
                case .howToPlay: HowToPlayView()
                case .settings: SettingsView(model: model)
                }
            }
            .foregroundStyle(Color("Ink"))
            #if os(macOS)
                .frame(minWidth: 520, minHeight: 520)
            #endif
        }
    }

    private var onlineTitle: String {
        let count = model.online.desk.turnsWaiting
        return count == 0 ? "Play Online" : "Play Online (\(count) Waiting)"
    }

    private var title: some View {
        ZStack {
            HStack(spacing: 3) {
                TornEdge(salt: 21).fill(Color.paper)
                TornEdge(salt: 22).fill(Color.paper).offset(y: 7)
                TornEdge(salt: 23).fill(Color.paper).offset(y: -4)
            }
            .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
            VStack(spacing: 4) {
                Text("Torn Letter").font(.system(size: 42, weight: .bold, design: .serif))
                Text("One color, one name,\nand everyone holds a piece.")
                    .font(.book(.subheadline, weight: .regular).italic())
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.paperInk)
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: 420, minHeight: 170)
        // The paper would otherwise stretch to fill a tall screen.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 20)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func button(_ title: String, _ id: String, isMain: Bool = false, action: @escaping () -> Void) -> some View
    {
        Button(title, action: action).buttonStyle(ActionButtonStyle(isMain: isMain)).accessibilityIdentifier(id)
    }
}

/// Who plays the next letter.
struct NewLetterView: View {
    let model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var people = 1
    @State private var bots = 2
    @State private var level = BotLevel.apprentice
    @State private var names = ["", "Player 2", "Player 3", "Player 4", "Player 5"]

    private var total: Int { people + bots }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("People: \(people)", value: $people, in: 1...5)
                    Stepper("Computer players: \(bots)", value: $bots, in: 0...4)
                } footer: {
                    Text(
                        (3...5).contains(total)
                            ? "Several people can share this device and pass it around."
                            : "A letter needs three to five players.")
                }
                if bots > 0 {
                    Section {
                        Picker("Computer players", selection: $level) {
                            ForEach(BotLevel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    } footer: {
                        Text(level.about)
                    }
                }
                if people > 1 {
                    Section("Names") {
                        ForEach(0..<people, id: \.self) { TextField("Player \($0 + 1)", text: $names[$0]) }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Letter")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Deal") {
                        dismiss()
                        model.startLetter(players: players)
                    }
                    .disabled(!(3...5).contains(total))
                    .accessibilityIdentifier("deal")
                }
            }
            .onAppear { names[0] = model.preferences.playerName }
        }
    }

    private var players: [Player] {
        let seated = (0..<people).map { seat in
            let name = names[seat].trimmingCharacters(in: .whitespaces)
            let fallback = seat == 0 ? model.preferences.playerName : "Player \(seat + 1)"
            // "Pass to You" would read oddly at a shared table.
            let shown = name.isEmpty ? fallback : name
            return Player(name: people > 1 && shown == "You" ? "Player \(seat + 1)" : shown, kind: .person)
        }
        return seated + LetterTable.opponents(bots, level: level)
    }
}

extension BotLevel {
    var about: String {
        switch self {
        case .apprentice: "Apprentices go by the seals alone. Good for a first letter."
        case .clerk: "Clerks work out which scraps each rival could hold."
        case .scholar: "Scholars weigh every rival’s scraps together. They are very hard to beat."
        }
    }
}

struct SettingsView: View {
    @Bindable var model: GameModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $model.preferences.playerName)
                }
                Section {
                    Picker("Pace of computer players", selection: $model.preferences.pace) {
                        ForEach(Preferences.Pace.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Section {
                    Toggle("Sounds", isOn: $model.preferences.hasSound)
                }
                Section {
                    Toggle("Color words on the chart", isOn: $model.preferences.showsColorWords)
                } footer: {
                    Text("Tapping a color always describes it in words: its hue, how light it is, and how bold it is.")
                }
                Section("About the Names") {
                    Text(
                        "The colors and names come from Robert Ridgway’s Color Standards and Color Nomenclature, "
                            + "published in Washington in 1912. Each color was measured from a scan of the printed book, "
                            + "so it may differ a little from the original paint.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct HowToPlayView: View {
    @Environment(\.dismiss) private var dismiss

    private let rules: [(String, String)] = [
        (
            "The Letter",
            "An artist wrote to order one last color, and the letter was torn up. One of the 24 colors and one of the "
                + "24 names are the answer. The name really is that color’s name."
        ),
        (
            "Your Scraps",
            "Each player holds two scraps: one true fact about the color, and one about the name. All the scraps "
                + "together fit only one color and one name."
        ),
        (
            "Ask",
            "On your turn, show one rival a color and a name, and ask whether that could be it. They say yes only if "
                + "both of their scraps allow it. If not, they put their seal on the color or the name. If both are "
                + "wrong they admit only one, and they choose which."
        ),
        ("Ask One, Owe One", "Whoever you ask then asks you a question in return. Then the next player takes a turn."),
        (
            "Call",
            "When you are sure, call the color and the name. Every rival answers. If nobody can refuse it, you win. If "
                + "somebody can, your turn ends, and the whole table has heard the answers."
        ),
        (
            "The Notebook",
            "The notebook lists every scrap a rival could still hold, given what they have said. Tap one to see which "
                + "colors or names it allows."
        ),
        (
            "Online",
            "Play Online sends a letter from device to device. Everyone moves when it suits them. If somebody leaves, or "
                + "takes longer than a week, a computer player takes over their seat."
        ),
        (
            "Hues",
            "Seven hue words go around the color wheel: red, orange, yellow, green, blue, violet, and purple. Pinks "
                + "count as reds, browns as oranges, and olives as yellows. Tap a color to see which it is."
        ),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(rules, id: \.0) { title, text in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).font(.book(.title3)).accessibilityAddTraits(.isHeader)
                            Text(text)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Color("Surround"))
            .navigationTitle("How to Play")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
