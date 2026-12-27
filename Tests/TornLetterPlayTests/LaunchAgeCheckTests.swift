import Testing

@testable import TornLetterPlay

@MainActor
@Suite struct LaunchAgeCheckTests {
    @Test func theCheckFinishesAfterTheAnswer() async {
        let check = LaunchAgeCheck()
        let (answers, answer) = AsyncStream<Void>.makeStream()
        check.start {
            for await _ in answers { break }
            return true
        }
        await Task.yield()
        #expect(!check.isFinished)
        check.skip()
        #expect(!check.isFinished, "a question on the screen can't be cut short")
        answer.yield()
        await check.waitUntilFinished()
        #expect(check.isFinished)
    }

    @Test func severalWindowsAskOnce() async {
        let check = LaunchAgeCheck()
        var asked = 0
        for _ in 0..<3 {
            check.start {
                asked += 1
                return true
            }
        }
        await check.waitUntilFinished()
        check.start {
            asked += 1
            return true
        }
        await Task.yield()
        #expect(asked == 1)
    }

    @Test func withNoWindowTheGameGoesOnAndTheNextCallAsks() async {
        let check = LaunchAgeCheck()
        check.start { false }
        await check.waitUntilFinished()
        await withCheckedContinuation { asked in
            check.start {
                asked.resume()
                return true
            }
        }
        #expect(check.isFinished)
    }

    @Test func skippingReleasesEveryoneWaiting() async {
        let check = LaunchAgeCheck()
        let waiting = (0..<3).map { _ in Task { await check.waitUntilFinished() } }
        await Task.yield()
        check.skip()
        for waiter in waiting { await waiter.value }
        #expect(check.isFinished)
    }
}
