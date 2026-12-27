import SwiftUI
import TornLetterCore
import TornLetterPlay

/// What is happening now, and what the person at the screen can do about it.
struct ActionPanel: View {
    let model: GameModel
    let table: LetterTable
    let isWide: Bool
    @State private var isCalling = false
    @State private var isKeyShown = false

    private var board: Board { table.game.letter.board }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch table.game.phase {
            case .solved(let seat, let guess): solved(by: seat, guess)
            case .turn where model.isViewersMove: turn
            case .owing where model.isViewersMove: owing
            case .question(let asker, _, let guess, _) where model.isViewersMove:
                answer("\(table.players[asker].name) asks: could it be this?", guess)
            case .call(let guess, _, _) where model.isViewersMove:
                answer("\(table.players[table.game.turnSeat].name) calls the letter", guess)
            default: listening
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Listening

    private var listening: some View {
        let event = table.game.events.last
        return Group {
            headline(event.map { table.line(for: $0, viewer: model.viewer) } ?? "\(activeName) starts.")
            if let guess = event?.guess {
                GuessView(board: board, color: guess.color, name: guess.name)
            }
            if let state = model.farState, state != .yours {
                Text(state.text).font(.subheadline).accessibilityIdentifier("far-state")
            }
        }
    }

    private var activeName: String { table.game.activeSeat.map { table.players[$0].name } ?? "" }

    // MARK: - Asking and Calling

    private var turn: some View {
        Group {
            lastWords
            headline("Your turn: ask or call")
            GuessView(board: board, color: model.selectedColor, name: model.selectedName)
            HStack(spacing: 8) {
                ForEach(table.players.indices.filter { $0 != model.viewer }, id: \.self) { askButton($0) }
            }
            Button("Call the Letter") {
                if model.lesson == nil { isCalling = true } else { call() }
            }
            .buttonStyle(ActionButtonStyle(isMain: true))
            .disabled(!mayCall)
            .accessibilityIdentifier("call")
            .confirmationDialog("Call the letter?", isPresented: $isCalling, titleVisibility: .visible) {
                Button("Call It") { call() }
            } message: {
                Text("If a rival can refuse it, everyone answers and your turn ends.")
            }
        }
    }

    private var owing: some View {
        Group {
            headline("\(table.players[table.game.turnSeat].name) asked you, so now you ask")
            GuessView(board: board, color: model.selectedColor, name: model.selectedName)
            askButton(table.game.turnSeat)
        }
    }

    private func askButton(_ seat: Int) -> some View {
        Button {
            if let guess = model.selection { model.play(.ask(seat: seat, guess)) }
        } label: {
            HStack(spacing: 6) {
                SealMark(seat: seat, size: 20)
                Text("Ask \(table.players[seat].name)").lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(ActionButtonStyle())
        .disabled(!mayAsk(seat))
        .accessibilityIdentifier("ask-\(seat)")
    }

    private func mayAsk(_ seat: Int) -> Bool {
        guard let viewer = model.viewer, let guess = model.selection else { return false }
        if let lesson = model.lesson { return lesson.step == .ask && seat == Lesson.rival && guess == lesson.marked }
        return table.game.mayAsk(viewer, seat, guess)
    }

    private var mayCall: Bool {
        guard let viewer = model.viewer, let guess = model.selection else { return false }
        if let lesson = model.lesson { return lesson.step == .call && guess == lesson.marked }
        return table.game.mayCall(viewer, guess)
    }

    private func call() {
        if let guess = model.selection { model.play(.call(guess)) }
    }

    // MARK: - Answering

    private func answer(_ title: String, _ guess: Guess) -> some View {
        let answers = model.viewer.map { table.game.truthfulAnswers(seat: $0, to: guess) } ?? []
        return Group {
            headline(title)
            GuessView(board: board, color: guess.color, name: guess.name)
            Text(reason(answers)).font(.subheadline)
            HStack(spacing: 8) {
                ForEach(answers, id: \.self) { answer in
                    Button(label(answer)) { model.play(.answer(answer)) }
                        .buttonStyle(ActionButtonStyle(isMain: answers.count == 1))
                        .accessibilityIdentifier("answer-\(answer.rawValue)")
                }
            }
        }
    }

    private func reason(_ answers: [Answer]) -> String {
        if answers.count > 1 { return "Both of your scraps rule it out. Admit only one, and choose which." }
        switch answers.first {
        case .notThatColor: return "Your color scrap rules it out, so the color takes your seal."
        case .notThatName: return "Your name scrap rules it out, so the name takes your seal."
        default: return "Both of your scraps allow it."
        }
    }

    private func label(_ answer: Answer) -> String {
        switch answer {
        case .possible: "It Could Be"
        case .notThatColor: "Not That Color"
        case .notThatName: "Not That Name"
        }
    }

    // MARK: - The End

    private func solved(by seat: Int, _ guess: Guess) -> some View {
        Group {
            headline(seat == model.viewer ? "You solved the letter" : "\(table.players[seat].name) solved the letter")
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(board.colors[guess.color]))
                    .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(board.names[guess.name].fullName).font(.book(.title2)).foregroundStyle(Color.paperInk)
                    Text("Named after \(board.names[guess.name].kind.phrase)")
                        .font(.subheadline)
                        .foregroundStyle(Color.paperInk)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(TornEdge(salt: 40).fill(Color.paper))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("solution")
            HStack(spacing: 8) {
                Button("See Every Name") { isKeyShown = true }
                    .buttonStyle(ActionButtonStyle())
                    .accessibilityIdentifier("see-key")
                if model.lesson == nil, case .ordinary = table.origin {
                    Button("New Letter") { model.startLetter(players: table.players) }
                        .buttonStyle(ActionButtonStyle(isMain: true))
                        .accessibilityIdentifier("play-again")
                }
            }
        }
        .sheet(isPresented: $isKeyShown) { ChartKeyView(table: table) }
    }

    // MARK: - Shared Parts

    private func headline(_ text: String) -> some View {
        Text(text).font(.headline).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("headline")
    }

    /// The last thing said, kept in sight when a turn starts. A phone has no room for it.
    @ViewBuilder private var lastWords: some View {
        if isWide, model.lesson == nil, let event = table.game.events.last {
            Text(table.line(for: event, viewer: model.viewer))
                .font(.caption)
                .foregroundStyle(Color("Ink").opacity(0.75))
        }
    }
}

extension Event {
    var guess: Guess {
        switch self {
        case .asked(_, _, let guess, _), .answered(_, let guess, _), .called(_, let guess), .refuted(_, let guess),
            .solved(_, let guess):
            guess
        }
    }
}

/// After the letter is solved: every color with its real name, and what everyone was holding.
struct ChartKeyView: View {
    let table: LetterTable
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let letter = table.game.letter
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("The Scraps").font(.book(.title3)).accessibilityAddTraits(.isHeader)
                    ForEach(letter.seats, id: \.self) { seat in
                        HStack(alignment: .top, spacing: 8) {
                            SealMark(seat: seat, size: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(table.players[seat].name).font(.headline)
                                Text("The color is \(letter.colorScrap(seat).fact.text).")
                                Text("The name is \(letter.nameScrap(seat).fact.text).")
                            }
                            .font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("The Chart").font(.book(.title3)).accessibilityAddTraits(.isHeader)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], alignment: .leading, spacing: 10
                    ) {
                        ForEach(letter.board.colors.indices, id: \.self) { cell in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(Color(letter.board.colors[cell]))
                                    .frame(width: 40, height: 40)
                                Text(letter.board.trueName(ofColor: cell).map { letter.board.names[$0].fullName } ?? "")
                                    .font(.book(.subheadline, weight: cell == letter.answerColor ? .bold : .regular))
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color("Surround"))
            .foregroundStyle(Color("Ink"))
            .navigationTitle("Every Name")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
            .frame(minWidth: 560, minHeight: 560)
        #endif
    }
}
