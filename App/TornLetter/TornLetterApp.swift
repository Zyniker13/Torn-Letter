import SwiftUI
import TornLetterPlay

@main
struct TornLetterApp: App {
    @State private var model: GameModel

    init() {
        let sounds = Sounds()
        _model = State(
            initialValue: GameModel(
                launch: LaunchOptions(ProcessInfo.processInfo), sound: { sounds.play($0) }))
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(Color("AccentColor"))
                #if os(macOS)
                    .frame(minWidth: 900, minHeight: 600)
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
    /// Play far letters with a stand-in for Game Center, which has other players in it.
    var hasFarPlayers = false

    init() {}

    /// The UI tests set these in the environment, because a Mac app takes words after its name for
    /// files to open.
    init(_ process: ProcessInfo) {
        self.init(process.environment["TORN_LETTER_TEST"]?.split(separator: " ").map(String.init) ?? [])
    }

    init(_ arguments: [String]) {
        isFresh = arguments.contains("--fresh")
        skipsLesson = arguments.contains("--skip-lesson")
        isFast = arguments.contains("--fast")
        hasFarPlayers = arguments.contains("--far")
        if let flag = arguments.firstIndex(of: "--seed"), arguments.indices.contains(flag + 1) {
            seed = UInt64(arguments[flag + 1])
        }
    }
}

struct RootView: View {
    @Bindable var model: GameModel
    @Environment(\.scenePhase) private var scenePhase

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
        .task {
            // Game Center may have something to show too, and Apple's check comes first.
            await LaunchAgeCheck.shared.waitUntilFinished()
            model.online.watch()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await model.online.desk.refresh() } }
        }
    }
}
