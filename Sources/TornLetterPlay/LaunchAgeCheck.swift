import Observation

/// Where the launch age check stands. Some places have laws that make every app ask Apple, at
/// launch, whether an age check applies to the player. Anything that would put up its own screen
/// at launch waits for this, so that it never competes with Apple's.
///
/// The check finishes on every path: answered, declined, not needed here, or not available. The
/// age itself never reaches the game.
@MainActor
@Observable
public final class LaunchAgeCheck {
    /// The app's one check. Every window shares it, so the player is asked once per launch at most.
    public static let shared = LaunchAgeCheck()

    /// True once the check is over for this launch, whatever the answer was.
    public private(set) var isFinished = false

    private enum Stage { case waiting, asking, asked }
    @ObservationIgnored private var stage = Stage.waiting
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {}

    /// Asks once per launch. `ask` returns false when it had no window to ask from: the game goes
    /// on, and the next call asks again.
    public func start(_ ask: @escaping @MainActor () async -> Bool) {
        guard stage == .waiting else { return }
        stage = .asking
        Task {
            stage = await ask() ? .asked : .waiting
            finish()
        }
    }

    /// Finishes without asking, where Apple's check can't run.
    public func skip() {
        guard stage == .waiting else { return }
        finish()
    }

    /// Returns once the check is over, or at once when it already is.
    public func waitUntilFinished() async {
        if isFinished { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        let waiting = waiters
        waiters = []
        for waiter in waiting { waiter.resume() }
    }
}
