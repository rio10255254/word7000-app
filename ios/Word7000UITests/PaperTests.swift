import XCTest

/// What the papers do: the marks written on them, growing into the page they
/// open, a word's pages turned like a dictionary's, and a mock exam put down
/// and taken up again.
final class PaperTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingSampleProgress", "-uiTestingFakePlans"]
            + (extra.contains("-uiTestingDark") ? [] : ["-uiTestingLight"]) + extra
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        return app
    }

    private func tab(_ app: XCUIApplication, _ labels: [String]) {
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch.tap()
        sleep(1)
    }

    func testMarksAreWrittenOnThePracticePapers() {
        let app = launch(["-uiTestingMarks"])
        tab(app, ["練習", "Practice"])
        let quiz = app.buttons["practice-exam-style"]
        XCTAssertTrue(quiz.waitForExistence(timeout: 5))
        XCTAssertTrue((quiz.value as? String ?? "").contains("10 / 10"), "\(quiz.value ?? "")")
        snap(app, "marks-practice-light")
        app.terminate()
        let dark = launch(["-uiTestingMarks", "-uiTestingDark"])
        tab(dark, ["練習", "Practice"])
        snap(dark, "marks-practice-dark")
        dark.terminate()
        let leather = launch(["-uiTestingMarks", "-uiTestingLeather"])
        tab(leather, ["練習", "Practice"])
        snap(leather, "marks-practice-leather")
    }

    func testMarksAreWrittenOnTheClassicTiles() {
        let app = launch(["-uiTestingMarks", "-uiTestingClassic"])
        sleep(2)
        XCTAssertTrue((app.buttons["today-quiz"].value as? String ?? "").contains("5 / 10"))
        snap(app, "marks-classic-light")
        app.terminate()
        let dark = launch(["-uiTestingMarks", "-uiTestingClassic", "-uiTestingDark"])
        sleep(2)
        snap(dark, "marks-classic-dark")
    }

    /// A round opened from its paper is left only with its ✕, never by a
    /// swipe down, and an exam left halfway goes on where it stopped, also
    /// after the app was closed.
    func testAMockExamGoesOnWhereItStopped() {
        let app = launch()
        app.openPractice("practice-mock")
        let first = app.buttons["exam-option-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        sleep(1)
        for _ in 0..<2 {
            app.buttons["exam-option-1"].tap()
            sleep(1)
        }
        XCTAssertTrue(app.staticTexts["exam-position"].label.hasPrefix("3 /"))
        app.staticTexts["exam-position"].press(forDuration: 0.05, thenDragTo: app.buttons["exam-option-3"])
        app.swipeDown(velocity: .fast)
        sleep(1)
        XCTAssertTrue(first.exists, "a swipe down closed the exam")

        app.buttons["exam-close"].tap()
        // Back on the page: the exam leads, and says how far it got.
        let mock = app.buttons["practice-mock"]
        XCTAssertTrue(mock.waitForExistence(timeout: 5))
        sleep(1)
        snap(app, "exam-left-halfway")
        XCTAssertTrue(mock.label.contains("2 / 50") || mock.label.contains("2 of 50"), mock.label)
        app.closeAfterSaving()

        let again = XCUIApplication()
        again.launchArguments = ["-uiTestingLight", "-uiTestingFakePlans"]
        again.launch()
        XCTAssertTrue(again.buttons["today-start"].waitForExistence(timeout: 10))
        again.openPractice("practice-mock")
        XCTAssertTrue(again.buttons["exam-resume"].waitForExistence(timeout: 5))
        sleep(1)
        snap(again, "exam-resume")
        again.buttons["exam-resume"].tap()
        XCTAssertTrue(again.staticTexts["exam-position"].waitForExistence(timeout: 5))
        XCTAssertTrue(again.staticTexts["exam-position"].label.hasPrefix("3 /"))
        again.buttons["exam-submit"].tap()
        XCTAssertTrue(again.buttons["exam-submit-confirm"].waitForExistence(timeout: 5))
        again.buttons["exam-submit-confirm"].tap()
        XCTAssertTrue(again.staticTexts["exam-summary"].waitForExistence(timeout: 5))
        again.buttons["exam-done"].tap()
        // Handed in: the next one is a new paper.
        again.openPractice("practice-mock")
        XCTAssertTrue(again.staticTexts["exam-position"].waitForExistence(timeout: 5))
        XCTAssertTrue(again.staticTexts["exam-position"].label.hasPrefix("1 /"))
    }

    func testAWordsPageTurnsToTheNextWord() {
        let app = launch()
        tab(app, ["單字", "Words"])
        let row = app.cells.element(boundBy: 3)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let next = app.buttons["word-next"], previous = app.buttons["word-previous"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        sleep(1)
        snap(app, "word-page")
        let coming = next.label, before = previous.label
        app.swipeLeft()
        sleep(1)
        XCTAssertNotEqual(next.label, coming, "the page did not turn")
        snap(app, "word-page-next")
        // The new page keeps the margins of the one before.
        let window = app.windows.firstMatch.frame
        // The pages waiting either side are there too, off the screen.
        let shown = app.cells.allElementsBoundByIndex.map(\.frame).filter { $0.minX < window.midX && $0.maxX > window.midX }
        XCTAssertFalse(shown.isEmpty)
        for frame in shown { XCTAssertEqual(frame.minX, window.maxX - frame.maxX, accuracy: 2, "\(frame)") }
        // Scrolled to its end, the last card stands clear of the guide words.
        app.swipeUp()
        app.swipeUp()
        sleep(1)
        snap(app, "word-page-end")
        previous.tap()
        sleep(1)
        XCTAssertEqual(next.label, coming)
        XCTAssertEqual(previous.label, before)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    /// A new learner's calendar: dots, and today ringed.
    func testTheCalendarStartsBlank() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingFakePlans"]
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        tab(app, ["我", "Me"])
        for _ in 0..<3 where !app.descendants(matching: .any)["me-calendar"].firstMatch.isHittable { app.swipeUp() }
        sleep(1)
        snap(app, "calendar-new")
        app.terminate()
        let sample = launch()
        tab(sample, ["我", "Me"])
        for _ in 0..<3 where !sample.descendants(matching: .any)["me-calendar"].firstMatch.isHittable { sample.swipeUp() }
        sleep(1)
        snap(sample, "calendar-sample")
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("paper-" + name + ".png"))
    }
}
