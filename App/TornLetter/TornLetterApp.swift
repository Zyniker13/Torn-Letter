import SwiftUI

@main
struct TornLetterApp: App {
    @State private var model: GameModel

    init() {
        let sounds = Sounds()
        _model = State(
            initialValue: GameModel(
                launch: LaunchOptions(ProcessInfo.processInfo.arguments), sound: { sounds.play($0) }))
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(Color("AccentColor"))
                #if os(macOS)
                    .frame(minWidth: 940, minHeight: 680)
                #endif
        }
        #if os(macOS)
            .defaultSize(width: 1120, height: 760)
        #endif
    }
}

/// Switches for the tests. A player never sees them.
struct LaunchOptions: Equatable {
    /// Start from nothing, and keep nothing.
    var isFresh = false
    var skipsLesson = false
    /// Deal this letter for every new game.
    var seed: UInt64?
    var isFast = false

    init() {}

    init(_ arguments: [String]) {
        isFresh = arguments.contains("--fresh")
        skipsLesson = arguments.contains("--skip-lesson")
        isFast = arguments.contains("--fast")
        if let flag = arguments.firstIndex(of: "--seed"), arguments.indices.contains(flag + 1) {
            seed = UInt64(arguments[flag + 1])
        }
    }
}

struct RootView: View {
    @Bindable var model: GameModel

    var body: some View {
        ZStack {
            Color("Surround").ignoresSafeArea()
            if model.table == nil {
                MenuView(model: model)
            } else {
                TableView(model: model)
            }
        }
        .foregroundStyle(Color("Ink"))
        .launchAgeCheck()
    }
}
