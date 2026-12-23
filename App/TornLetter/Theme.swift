import ColorBook
import SwiftUI
import TornLetterCore

extension Color {
    init(_ color: BoardColor) {
        self.init(
            .sRGB, red: Double(color.srgb.red) / 255, green: Double(color.srgb.green) / 255,
            blue: Double(color.srgb.blue) / 255)
    }

    /// Letter paper and its ink look the same in light and dark mode, as paper does.
    static let paper = Color(.sRGB, red: 0.984, green: 0.969, blue: 0.925)
    static let paperInk = Color(.sRGB, red: 0.114, green: 0.129, blue: 0.141)
}

/// A player's wax seal: a color and a shape, so neither has to be told apart alone.
struct SealStyle {
    let symbol: String
    let color: Color

    static let all = [
        SealStyle(symbol: "key.fill", color: Color(.sRGB, red: 0.60, green: 0.16, blue: 0.14)),
        SealStyle(symbol: "bird.fill", color: Color(.sRGB, red: 0.13, green: 0.29, blue: 0.51)),
        SealStyle(symbol: "crown.fill", color: Color(.sRGB, red: 0.43, green: 0.29, blue: 0.08)),
        SealStyle(symbol: "bell.fill", color: Color(.sRGB, red: 0.16, green: 0.38, blue: 0.25)),
        SealStyle(symbol: "moon.fill", color: Color(.sRGB, red: 0.37, green: 0.22, blue: 0.44)),
    ]

    static func of(_ seat: Int) -> SealStyle { all[seat % all.count] }
}

struct SealMark: View {
    let seat: Int
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: SealStyle.of(seat).symbol)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(SealStyle.of(seat).color))
            .overlay(Circle().strokeBorder(.white, lineWidth: max(1, size / 14)))
            .accessibilityHidden(true)
    }
}

extension NameKind {
    var symbol: String {
        switch self {
        case .plant: "leaf"
        case .animal: "pawprint"
        case .food: "fork.knife"
        case .mineral: "diamond"
        case .chemist: "testtube.2"
        case .place: "mappin.and.ellipse"
        case .person: "person"
        case .thing: "cube"
        }
    }
}

/// The torn edges of a scrap. Each `salt` tears differently, and always the same way.
struct TornEdge: Shape {
    let salt: UInt64

    func path(in rect: CGRect) -> Path {
        var rng = SeededRNG(seed: salt)
        let teeth = max(3, Int(rect.height / 9))
        let depth: CGFloat = 5
        func bite() -> CGFloat { CGFloat(rng.below(1_000)) / 1_000 * depth }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + bite(), y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - bite(), y: rect.minY))
        for tooth in 1...teeth {
            let y = rect.minY + rect.height * CGFloat(tooth) / CGFloat(teeth)
            path.addLine(to: CGPoint(x: rect.maxX - bite(), y: y))
        }
        for tooth in 0..<teeth {
            let y = rect.maxY - rect.height * CGFloat(tooth) / CGFloat(teeth)
            path.addLine(to: CGPoint(x: rect.minX + bite(), y: y))
        }
        path.closeSubpath()
        return path
    }
}

extension Font {
    /// The serif face used for color names and for the words on scraps.
    static func book(_ style: TextStyle, weight: Weight = .semibold) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

/// The app's two button looks: solid for the main action, outlined for the rest.
struct ActionButtonStyle: ButtonStyle {
    var isMain = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(isMain ? Color("Surround") : Color("Ink"))
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isMain ? Color("Ink") : Color("Panel"))
            )
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color("Ink").opacity(isMain ? 0 : 0.55)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .contentShape(Rectangle())
    }
}
