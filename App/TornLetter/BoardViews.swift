import ColorBook
import SwiftUI
import TornLetterCore
import TornLetterPlay

/// How one cell of the board stands for the person at the screen.
struct CellState {
    var isSelected = false
    var isOpen = true
    /// Whether the tapped scrap allows it.
    var isLit = false
    /// Whether the lesson points at it.
    var isMarked = false
    var seals: [Int] = []

    /// What VoiceOver adds after the description.
    func spoken(players: [Player], viewer: Int?) -> String {
        var parts: [String] = []
        if isMarked { parts.append("Marked by the guide") }
        if isLit { parts.append("Allowed by the scrap") }
        if !seals.isEmpty {
            let names = seals.map { $0 == viewer ? "you" : players[$0].name }
            parts.append("Sealed by " + names.formatted(.list(type: .and)))
        } else if !isOpen {
            parts.append("Ruled out by your scrap")
        }
        return parts.joined(separator: ". ")
    }
}

extension GameModel {
    func colorState(_ cell: Int) -> CellState {
        CellState(
            isSelected: selectedColor == cell || openGuess?.color == cell,
            isOpen: view?.openColors.contains(cell) ?? !isSealed(cell, \.sealedColors),
            isLit: highlight?.colors?.contains(cell) ?? false,
            isMarked: lesson?.marked?.color == cell && selectedColor != cell,
            seals: seals(cell, \.sealedColors))
    }

    func nameState(_ cell: Int) -> CellState {
        CellState(
            isSelected: selectedName == cell || openGuess?.name == cell,
            isOpen: view?.openNames.contains(cell) ?? !isSealed(cell, \.sealedNames),
            isLit: highlight?.names?.contains(cell) ?? false,
            isMarked: lesson?.marked?.name == cell && selectedName != cell,
            seals: seals(cell, \.sealedNames))
    }

    private func seals(_ cell: Int, _ half: KeyPath<Record, CellSet>) -> [Int] {
        guard let records = table?.game.records else { return [] }
        return records.indices.filter { records[$0][keyPath: half].contains(cell) }
    }

    private func isSealed(_ cell: Int, _ half: KeyPath<Record, CellSet>) -> Bool { !seals(cell, half).isEmpty }
}

/// The 24 colors, laid out like a paint chart. A color that is ruled out shrinks, so its hue
/// still reads true.
struct ColorChart: View {
    let model: GameModel
    let board: Board
    var cellHeight: CGFloat = 44

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<(board.colors.count / Board.columns), id: \.self) { row in
                GridRow {
                    ForEach(0..<Board.columns, id: \.self) { column in
                        cell(row * Board.columns + column)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Colors")
    }

    private func cell(_ cell: Int) -> some View {
        let state = model.colorState(cell)
        let color = board.colors[cell]
        return Button {
            model.tapColor(cell)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(color))
                    .overlay {
                        if model.preferences.showsColorWords, state.isOpen {
                            Text(color.point.everydayWord)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(color.srgb.luminance > 0.18 ? Color.black : Color.white)
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, state.isOpen ? 3 : max(15, cellHeight * 0.18))
                    .padding(.vertical, state.isOpen ? 3 : cellHeight * 0.28)
                sealRow(state.seals)
            }
            .frame(maxWidth: .infinity, minHeight: cellHeight, maxHeight: cellHeight)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color("Panel").opacity(state.isOpen ? 1 : 0.45)))
            .overlay { CellOutline(state: state, cornerRadius: 8) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(board.description(ofColor: cell))
        .accessibilityValue(state.spoken(players: model.table?.players ?? [], viewer: model.viewer))
        .accessibilityAddTraits(state.isSelected ? .isSelected : [])
        .accessibilityIdentifier("color-\(cell)")
    }

    private func sealRow(_ seals: [Int]) -> some View {
        HStack(spacing: -5) {
            ForEach(seals, id: \.self) { SealMark(seat: $0, size: 18) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(2)
    }
}

/// The names in alphabetical order, read down each column.
struct NameList: View {
    let model: GameModel
    let board: Board
    var columns = 3
    var rowHeight: CGFloat = 36

    var body: some View {
        let rows = (board.names.count + columns - 1) / columns
        HStack(alignment: .top, spacing: 6) {
            ForEach(0..<columns, id: \.self) { column in
                VStack(spacing: 2) {
                    ForEach((column * rows)..<min((column + 1) * rows, board.names.count), id: \.self) { row($0) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Names")
    }

    private func row(_ cell: Int) -> some View {
        let state = model.nameState(cell)
        let name = board.names[cell]
        return Button {
            model.tapName(cell)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: name.kind.symbol)
                    .font(.caption2)
                    .foregroundStyle(state.isSelected ? Color("Surround") : Color("Ink").opacity(0.6))
                    .frame(width: 14)
                Text(name.root)
                    .font(.book(.subheadline, weight: state.isOpen ? .semibold : .regular))
                    .strikethrough(!state.isOpen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .opacity(state.isOpen || state.isSelected ? 1 : 0.7)
                Spacer(minLength: 0)
                HStack(spacing: -5) {
                    ForEach(state.seals, id: \.self) { SealMark(seat: $0, size: 16) }
                }
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: rowHeight)
            .foregroundStyle(state.isSelected ? Color("Surround") : Color("Ink"))
            .background(RoundedRectangle(cornerRadius: 6).fill(state.isSelected ? Color("Ink") : .clear))
            .overlay { CellOutline(state: state, cornerRadius: 6) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name.root). \(board.description(ofName: cell))")
        .accessibilityValue(state.spoken(players: model.table?.players ?? [], viewer: model.viewer))
        .accessibilityAddTraits(state.isSelected ? .isSelected : [])
        .accessibilityIdentifier("name-\(cell)")
    }
}

/// A heavy line around a selection, a dashed one around what a scrap allows, and an accent one
/// around what the lesson points at.
private struct CellOutline: View {
    let state: CellState
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        if state.isSelected {
            shape.strokeBorder(Color("Ink"), lineWidth: 3.5)
        } else if state.isMarked {
            shape.strokeBorder(Color("AccentColor"), lineWidth: 3)
                .overlay(alignment: .topLeading) {
                    Image(systemName: "hand.point.up.left.fill")
                        .font(.caption)
                        .foregroundStyle(Color("Surround"))
                        .padding(3)
                        .background(Circle().fill(Color("AccentColor")))
                        .offset(x: -5, y: -6)
                }
        } else if state.isLit {
            shape.strokeBorder(Color("Ink"), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
        }
    }
}

/// A color and a name together, as they are asked about or called.
struct GuessView: View {
    let board: Board
    var color: Int?
    var name: Int?

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 6)
                .fill(color.map { Color(board.colors[$0]) } ?? .clear)
                .overlay {
                    if color == nil {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color("Ink").opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(name.map { board.names[$0].root } ?? "No name picked")
                    .font(.book(.headline))
                    .opacity(name == nil ? 0.6 : 1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color("Ink").opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let parts = [
            color.map(board.description(ofColor:)) ?? "No color picked",
            name.map(board.description(ofName:)),
        ]
        return parts.compactMap(\.self).joined(separator: ". ")
    }
}

/// One of the person's own scraps, on torn letter paper.
struct ScrapCard: View {
    let label: String
    let text: String
    let salt: UInt64
    let isLit: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption2.weight(.semibold)).opacity(0.7)
                Text("…\(text)…")
                    .font(.book(.subheadline, weight: .regular).italic())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.paperInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(TornEdge(salt: salt).fill(Color.paper).shadow(color: .black.opacity(0.2), radius: 1.5, y: 1))
            .overlay {
                if isLit { TornEdge(salt: salt).stroke(Color("Ink"), style: StrokeStyle(lineWidth: 2, dash: [5, 3])) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(text)")
        .accessibilityHint("Shows what it allows")
        .accessibilityAddTraits(isLit ? .isSelected : [])
    }
}
