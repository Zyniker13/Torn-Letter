import XCTest

@MainActor
final class TornLetterUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["--fresh", "--fast"] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Scrolls the board if it has to, then taps.
    private func tap(_ target: XCUIElement, _ message: String) {
        XCTAssertTrue(target.waitForExistence(timeout: 15), message)
        for _ in 0..<4 where !target.isHittable { app.swipeUp() }
        for _ in 0..<4 where !target.isHittable { app.swipeDown() }
        target.tap()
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
        if done.waitForExistence(timeout: 3) { done.tap() }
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
        element("ask-1").tap()
        let answer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'answer-'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 20), "the rival answers, then asks in return")
        shoot("owed-question")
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
        // Labels and traits. The chart's swatches are the game itself, so contrast is checked by
        // eye instead.
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
    }
}
