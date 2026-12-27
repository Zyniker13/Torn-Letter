import SwiftUI
import TornLetterCore
import TornLetterPlay

/// The letter being played. A phone stacks the board above the controls; a wider screen puts
/// the notebook beside them.
struct TableView: View {
    @Bindable var model: GameModel
    @State private var isNotebookShown = false
    @State private var notebookPage: NotebookPage = .talk
    @State private var isLeaving = false

    var body: some View {
        if let table = model.table {
            GeometryReader { space in
                let isWide = space.size.width >= 820
                VStack(spacing: 0) {
                    header(table, isWide: isWide)
                    if isWide {
                        wide(table, height: space.size.height)
                    } else {
                        compact(table, height: space.size.height)
                    }
                }
            }
            .overlay { if let seat = model.handOffSeat { HandOffView(model: model, name: table.players[seat].name) } }
            .sheet(isPresented: $isNotebookShown) {
                NavigationStack {
                    ScrollView { NotebookView(model: model, table: table, page: $notebookPage).padding() }
                        .background(Color("Surround"))
                        .navigationTitle("Notebook")
                        #if os(iOS)
                            .navigationBarTitleDisplayMode(.inline)
                        #endif
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isNotebookShown = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .confirmationDialog("Leave this letter?", isPresented: $isLeaving) {
                Button(model.lesson == nil ? "Leave" : "Skip the Lesson") {
                    if model.lesson == nil { model.leaveTable() } else { model.finishLesson() }
                }
            } message: {
                Text(
                    model.lesson == nil
                        ? "It is saved, and you can continue it from the menu."
                        : "You can play it any time from the menu.")
            }
        }
    }

    // MARK: - Layouts

    /// Fits the whole board above the controls on most phones, so that picking a color and a name
    /// needs no scrolling. On a small phone, or with large text, the board scrolls.
    private func compact(_ table: LetterTable, height: CGFloat) -> some View {
        // What is left for the chart and the names after the header, scraps, controls, and gaps.
        let space = height - 350
        let nameHeight = min(max(space * 0.6 / 8 - 2, 30), 42)
        let colorHeight = min(max(space * 0.4 / 4 - 6, 36), 56)
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    scraps
                    ColorChart(model: model, board: table.game.letter.board, cellHeight: colorHeight)
                    NameList(model: model, board: table.game.letter.board, rowHeight: nameHeight)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            controls(table, isWide: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color("Panel").ignoresSafeArea(edges: .bottom))
        }
    }

    /// The board grows to fill a tall screen, such as an iPad held upright.
    private func wide(_ table: LetterTable, height: CGFloat) -> some View {
        // What is left for the chart and the names after the header and the gaps.
        let space = height - 130
        let colorHeight = min(max(space * 0.45 / 4, 64), 104)
        let nameHeight = min(max(space * 0.55 / 8 - 2, 38), 60)
        return HStack(alignment: .top, spacing: 20) {
            ScrollView {
                VStack(spacing: 16) {
                    ColorChart(model: model, board: table.game.letter.board, cellHeight: colorHeight)
                    NameList(model: model, board: table.game.letter.board, rowHeight: nameHeight)
                }
                .padding(.vertical, 12)
            }
            ScrollView {
                VStack(spacing: 14) {
                    scraps
                    controls(table, isWide: true)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color("Panel")))
                    NotebookView(model: model, table: table, page: $notebookPage)
                }
                .padding(.vertical, 12)
            }
            .frame(width: 360)
        }
        .padding(.horizontal, 20)
    }

    // MARK: - Parts

    private func header(_ table: LetterTable, isWide: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                if !model.isSolved, model.farID == nil {
                    isLeaving = true
                } else if model.lesson == nil {
                    model.leaveTable()
                } else {
                    model.finishLesson()
                }
            } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu")
            .accessibilityIdentifier("leave")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(table.players.indices, id: \.self) { playerChip(table, $0, isWide: isWide) }
                }
            }
            if !isWide {
                Button {
                    openNotebook(notebookPage, isWide: false)
                } label: {
                    Image(systemName: "book.closed").font(.headline).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Notebook")
                .accessibilityIdentifier("notebook")
            }
        }
        .padding(.horizontal, 8)
    }

    private func playerChip(_ table: LetterTable, _ seat: Int, isWide: Bool) -> some View {
        let isActive = table.game.activeSeat == seat
        let isViewer = seat == model.viewer
        return Button {
            openNotebook(isViewer ? .talk : .player(seat), isWide: isWide)
        } label: {
            HStack(spacing: 5) {
                SealMark(seat: seat, size: 20)
                Text(isViewer ? "You" : table.players[seat].name).font(.subheadline.weight(isActive ? .bold : .regular))
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 36)
            .background {
                if isActive {
                    Capsule().fill(Color("Ink")).overlay { Capsule().fill(Color("Panel")).padding(2) }
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isActive ? "To move" : "")
        .accessibilityHint("Opens the notebook")
        .accessibilityIdentifier("player-\(seat)")
    }

    private func openNotebook(_ page: NotebookPage, isWide: Bool) {
        // The lesson asks for a rival's page, so it opens there.
        notebookPage = model.lesson?.step == .notebook ? .player(Lesson.rival) : page
        if !isWide { isNotebookShown = true }
        model.openedNotebook()
    }

    @ViewBuilder private var scraps: some View {
        if let view = model.view {
            HStack(spacing: 8) {
                ScrapCard(
                    label: "The color is", text: view.ownColorScrap.fact.text, salt: 11,
                    isLit: model.highlight?.colors == view.ownColorScrap.allows
                ) { model.tapScrap(view.ownColorScrap) }
                .accessibilityIdentifier("scrap-color")
                ScrapCard(
                    label: "The name is", text: view.ownNameScrap.fact.text, salt: 12,
                    isLit: model.highlight?.names == view.ownNameScrap.allows
                ) { model.tapScrap(view.ownNameScrap) }
                .accessibilityIdentifier("scrap-name")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The lesson keeps the buttons away until one of them is needed.
    private var showsActions: Bool {
        guard let lesson = model.lesson else { return true }
        return [.ask, .answer, .call, .done].contains(lesson.step)
    }

    @ViewBuilder private func controls(_ table: LetterTable, isWide: Bool) -> some View {
        VStack(spacing: 12) {
            if let lesson = model.lesson { LessonGuide(model: model, lesson: lesson) }
            if showsActions {
                ActionPanel(model: model, table: table, isWide: isWide)
            }
        }
    }
}

/// Covers the board while the device changes hands, so nobody sees another player's scraps.
struct HandOffView: View {
    let model: GameModel
    let name: String

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "envelope.fill").font(.system(size: 52)).accessibilityHidden(true)
            Text("Pass to \(name)").font(.book(.largeTitle))
            Text("The next screen shows \(name)’s two scraps.").multilineTextAlignment(.center)
            Button("I’m \(name)") { model.takeDevice() }
                .buttonStyle(ActionButtonStyle(isMain: true))
                .frame(maxWidth: 280)
                .accessibilityIdentifier("take-device")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Surround").ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
    }
}

/// The lesson's words for the step at hand.
struct LessonGuide: View {
    let model: GameModel
    let lesson: Lesson

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(lesson.title).font(.book(.title3)).accessibilityAddTraits(.isHeader)
            Text(lesson.text).font(.callout).fixedSize(horizontal: false, vertical: true)
            if lesson.isReading {
                Button(lesson.step == .done ? "Finish" : "Next") { model.nextLessonStep() }
                    .buttonStyle(ActionButtonStyle(isMain: true))
                    .accessibilityIdentifier("lesson-next")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}
