import SwiftUI
import TornLetterCore
import TornLetterPlay

enum NotebookPage: Hashable {
    case talk
    case player(Int)
}

/// What everyone has said, and which scraps each rival could still hold. It only collects what
/// has been said aloud, so it never knows more than the table does.
struct NotebookView: View {
    let model: GameModel
    let table: LetterTable
    @Binding var page: NotebookPage

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Page", selection: $page) {
                Text("Talk").tag(NotebookPage.talk)
                ForEach(table.players.indices.filter { $0 != model.viewer }, id: \.self) { seat in
                    Text(table.players[seat].name).tag(NotebookPage.player(seat))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            switch page {
            case .talk: talk
            case .player(let seat): suspects(seat)
            }
        }
        .foregroundStyle(Color("Ink"))
        .onChange(of: page) { _, new in if case .player = new { model.openedNotebook() } }
    }

    // MARK: - Talk

    @ViewBuilder private var talk: some View {
        let events = Array(table.game.events.enumerated().reversed())
        if events.isEmpty { Text("Nobody has asked anything yet.").font(.subheadline) }
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(events, id: \.offset) { _, event in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(table.game.letter.board.colors[event.guess.color]))
                        .frame(width: 26, height: 26)
                    Text(table.line(for: event, viewer: model.viewer)).font(.subheadline)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(table.line(for: event, viewer: model.viewer, describingColors: true))
            }
        }
    }

    // MARK: - A Rival's Scraps

    @ViewBuilder private func suspects(_ seat: Int) -> some View {
        let catalogue = table.game.letter.catalogue
        let record = table.game.records[seat]
        let name = table.players[seat].name
        Text("\(name) holds one scrap from each list. Tap one to see what it allows.").font(.subheadline)
        section(
            "About the Color", scraps: catalogue.colors, fits: { record.fitsColor($0) }, text: { $0.text },
            isLit: { model.highlight?.colors == $0 }, tap: { model.tapScrap($0) })
        section(
            "About the Name", scraps: catalogue.names, fits: { record.fitsName($0) }, text: { $0.text },
            isLit: { model.highlight?.names == $0 }, tap: { model.tapScrap($0) })
    }

    private func section<Fact>(
        _ title: String, scraps: [Scrap<Fact>], fits: (CellSet) -> Bool, text: @escaping (Fact) -> String,
        isLit: @escaping (CellSet) -> Bool, tap: @escaping (Scrap<Fact>) -> Void
    ) -> some View {
        let possible = scraps.filter { fits($0.allows) }
        let gone = scraps.filter { !fits($0.allows) }
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(title): \(possible.count) of \(scraps.count) possible")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(possible, id: \.self) { scrap in
                Button {
                    tap(scrap)
                } label: {
                    Text(text(scrap.fact))
                        .font(.book(.subheadline, weight: .regular))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .padding(.horizontal, 10)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color("Panel")))
                        .overlay {
                            if isLit(scrap.allows) {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(Color("Ink"), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isLit(scrap.allows) ? .isSelected : [])
            }
            if !gone.isEmpty {
                DisclosureGroup("Ruled out: \(gone.count)") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(gone, id: \.self) { scrap in
                            Text(text(scrap.fact)).strikethrough().font(.book(.footnote, weight: .regular)).opacity(
                                0.75)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                }
                .font(.subheadline)
            }
        }
    }
}
