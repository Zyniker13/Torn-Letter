import XCTest

@MainActor
final class TornLetterUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ options: String...) {
        #if os(macOS)
            // A window left open by an earlier run would come back in its old state.
            app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        #endif
        app.launchEnvironment["TORN_LETTER_TEST"] = (["--fresh", "--fast"] + options).joined(separator: " ")
        app.launch()
        app.activate()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Scrolls the board if it has to, then taps, or clicks on a Mac.
    private func tap(_ target: XCUIElement, _ message: String) {
        XCTAssertTrue(target.waitForExistence(timeout: 15), message)
        let ready = expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: target)
        XCTAssertEqual(XCTWaiter().wait(for: [ready], timeout: 15), .completed, "\(message), but it is disabled")
        #if os(macOS)
            // A Mac calls a control hittable even when it is scrolled out of sight.
            let page = app.scrollViews.containing(NSPredicate(format: "identifier == %@", target.identifier)).firstMatch
            if page.exists {
                for _ in 0..<12 where target.frame.maxY > page.frame.maxY { page.scroll(byDeltaX: 0, deltaY: -80) }
                for _ in 0..<12 where target.frame.minY < page.frame.minY { page.scroll(byDeltaX: 0, deltaY: 80) }
            }
            target.click()
        #else
            for _ in 0..<4 where !target.isHittable { app.swipeUp() }
            for _ in 0..<4 where !target.isHittable { app.swipeDown() }
            target.tap()
        #endif
    }

    /// The cell the guide points at. VoiceOver hears the same mark.
    private func marked(_ half: String) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND value CONTAINS 'Marked by the guide'", half)
        ).firstMatch
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testTheLessonFromStartToFinish() {
        launch()
        shoot("1-lesson-goal")
        tap(element("lesson-next"), "the lesson opens on the first launch")
        tap(element("scrap-color"), "the student has a color scrap")
        tap(marked("color-"), "a color is marked")
        tap(marked("name-"), "a name is marked")
        shoot("2-lesson-ask")
        tap(element("ask-1"), "the marked question can be asked")
        shoot("3-lesson-seal")
        tap(element("lesson-next"), "the seal is explained")
        shoot("4-lesson-answer")
        tap(element("answer-notThatName"), "the student may admit the name")
        tap(element("player-1"), "the rival opens the notebook")
        shoot("5-lesson-notebook")
        let done = app.buttons["Done"]
        if done.waitForExistence(timeout: 3) { tap(done, "the notebook closes") }
        tap(element("lesson-next"), "the lesson skips ahead")
        shoot("6-lesson-call")
        tap(marked("color-"), "the last color is marked")
        tap(marked("name-"), "the last name is marked")
        tap(element("call"), "the letter can be called")
        XCTAssertTrue(element("solution").waitForExistence(timeout: 15))
        shoot("7-lesson-solved")
        tap(element("lesson-next"), "the lesson ends")
        XCTAssertTrue(element("new-letter").waitForExistence(timeout: 15))
        shoot("8-menu")
    }

    func testANewLetterReachesThePlayersMove() {
        launch("--skip-lesson", "--seed", "3")
        tap(element("new-letter"), "the menu offers a new letter")
        shoot("new-letter")
        tap(app.buttons["deal"], "a letter can be dealt")
        XCTAssertTrue(element("color-23").waitForExistence(timeout: 15))
        // Seed 3 with three players starts with seat 0.
        tap(element("color-4"), "a color can be picked")
        tap(element("name-7"), "a name can be picked")
        XCTAssertTrue(element("ask-1").isEnabled)
        shoot("turn")
        tap(element("ask-1"), "the picked guess can be asked")
        let answer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'answer-'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 20), "the rival answers, then asks in return")
        shoot("owed-question")
    }

    func testALetterWithPeopleElsewhere() {
        launch("--skip-lesson", "--seed", "5", "--far")
        tap(element("online"), "the menu offers online play")
        shoot("online-empty")
        tap(element("new-far-letter"), "a far letter can be begun")
        shoot("online-new-letter")
        tap(app.buttons["deal-far"], "a far letter can be dealt")
        XCTAssertTrue(element("color-23").waitForExistence(timeout: 15))
        tap(element("color-4"), "a color can be picked")
        tap(element("name-7"), "a name can be picked")
        tap(element("ask-1"), "the person elsewhere can be asked")
        let answer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'answer-'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 20), "they answer, then ask in return")
        shoot("online-owed-question")
        tap(element("leave"), "a far letter can be left at any time")
        tap(element("online"), "the menu says a move is waiting")
        // A button's words are its label on a phone, and may be its title on a Mac.
        let waiting = app.descendants(matching: .any).matching(identifier: "far-letter").matching(
            NSPredicate(format: "label CONTAINS 'Your move' OR title CONTAINS 'Your move'"))
        XCTAssertTrue(waiting.firstMatch.waitForExistence(timeout: 15), "the list says whose move it is")
        shoot("online-list")
        tap(element("far-letter"), "the letter can be opened again")
        XCTAssertTrue(answer.waitForExistence(timeout: 20), "it goes on from the same question")
    }

    func testOnlinePlayAsksForAnAccount() {
        launch("--skip-lesson")
        tap(element("online"), "the menu offers online play")
        XCTAssertTrue(element("Play Online").waitForExistence(timeout: 15))
        XCTAssertFalse(element("new-far-letter").exists)
        shoot("online-signed-out")
    }

    func testScreensPassTheAccessibilityAudit() throws {
        launch("--skip-lesson", "--seed", "3")
        XCTAssertTrue(element("new-letter").waitForExistence(timeout: 15))
        try audit()
        tap(element("new-letter"), "the menu offers a new letter")
        tap(app.buttons["deal"], "a letter can be dealt")
        XCTAssertTrue(element("color-23").waitForExistence(timeout: 15))
        try audit()
    }

    private func audit() throws {
        // One run then lists everything there is to fix.
        continueAfterFailure = true
        defer { continueAfterFailure = false }
        // Labels and traits. The chart's swatches are the game itself, so contrast is checked by
        // eye instead.
        #if os(macOS)
            try app.performAccessibilityAudit(for: .sufficientElementDescription) { issue in
                // SwiftUI's layout shows up as groups on a Mac. VoiceOver reads what is in them, so
                // only a group with nothing in it needs words of its own.
                guard let element = issue.element else { return false }
                switch element.elementType {
                case .group: return element.descendants(matching: .any).count > 0
                // The system adds its own empty one, even on a Mac without a Touch Bar.
                case .touchBar: return true
                default: return false
                }
            }
        #else
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
        #endif
    }
}
