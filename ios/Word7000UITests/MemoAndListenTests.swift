import XCTest

/// The learner's own note on a card, the reminder that opens on a word, and
/// listening to a round of words.
final class MemoAndListenTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingSampleProgress"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        return app
    }

    private func turnCard(_ app: XCUIApplication) {
        let key = app.buttons["study-show-answer"]
        XCTAssertTrue(key.waitForExistence(timeout: 5) && key.wait(for: \.isHittable, toEqual: true, timeout: 5), app.debugDescription)
        key.tap()
    }

    private func write(_ app: XCUIApplication, _ text: String) {
        // A field that grows over several lines is a text view to UI tests.
        let field = app.descendants(matching: .any)["memo-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        field.typeText(text)
    }

    func testANoteWrittenOnTheCardIsThereNextTime() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark"])
        app.buttons["today-start"].tap()
        XCTAssertFalse(app.buttons["word-memo"].exists, "never before the answer")
        turnCard(app)
        let memo = app.buttons["word-memo"]
        XCTAssertTrue(memo.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "memo-1-pen")
        memo.tap()
        XCTAssertTrue(app.buttons["memo-save"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["memo-save"].isEnabled, "nothing written yet")
        write(app, "re + luck: lucky again")
        sleep(1)
        snapshot(app, "memo-2-writing")
        app.buttons["memo-save"].tap()
        let written = app.buttons.matching(NSPredicate(format: "identifier == 'word-memo' AND label CONTAINS 'lucky again'")).firstMatch
        XCTAssertTrue(written.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "memo-3-on-card")

        // Emptied again, it is gone.
        written.tap()
        let field = app.descendants(matching: .any)["memo-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30))
        app.buttons["memo-save"].tap()
        XCTAssertTrue(written.waitForNonExistence(timeout: 5))
    }

    /// The third miss: the cat asks for the learner's own way, in the same note.
    func testTheCatAsksForYourOwnWayOnTheThirdMiss() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark", "-uiTestingStuck"])
        // The missed words: today's own set, shuffled, may open on a new one.
        app.buttons["today-review"].tap()
        turnCard(app)
        app.buttons["study-grade-review"].tap()
        let ask = app.buttons["stuck-memo"]
        XCTAssertTrue(ask.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "memo-4-cat-asks")
        ask.tap()
        write(app, "my way")
        app.buttons["memo-save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'stuck-memo' AND label CONTAINS 'my way'")).firstMatch
            .waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "memo-5-in-the-note")
    }

    func testANoteOnTheWordsPageInTheLight() {
        let app = launch(["-uiTestingClassic", "-uiTestingLight"])
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["單字", "Words"])).firstMatch.tap()
        let word = app.staticTexts["abandoned"].firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        word.tap()
        let memo = app.buttons["word-memo"]
        XCTAssertTrue(memo.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "memo-6-word-page-empty")
        memo.tap()
        write(app, "a band on the run")
        app.buttons["memo-save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'word-memo' AND label CONTAINS 'band'")).firstMatch
            .waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "memo-7-word-page")
    }

    func testListeningOnceTheGoalIsMet() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark", "-uiTestingGoalDone"])
        let listen = app.buttons["today-listen"]
        XCTAssertTrue(listen.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "listen-1-home")
        let goal = app.buttons["today-start"].label
        listen.tap()

        let word = app.staticTexts["listen-word"]
        XCTAssertTrue(word.waitForExistence(timeout: 5), app.debugDescription)
        let first = word.label
        // It plays on its own: the meaning, the example, then the next word.
        sleep(4)
        snapshot(app, "listen-2-playing")
        let moved = NSPredicate(format: "label != %@", first)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: moved, evaluatedWith: word)], timeout: 30), .completed, "stuck on \(first)")

        app.buttons["listen-play"].tap()
        let held = word.label
        sleep(4)
        XCTAssertEqual(word.label, held, "paused")
        app.buttons["listen-next"].tap()
        XCTAssertNotEqual(word.label, held)
        app.buttons["listen-previous"].tap()
        XCTAssertEqual(word.label, held)

        // Not sure of it, then sure after all.
        let unsure = app.buttons["listen-unsure"]
        let before = unsure.label
        unsure.tap()
        XCTAssertTrue(unsure.wait(for: \.label, toEqual: before == "這個不熟" ? "在錯題本了" : "In your missed words", timeout: 3), unsure.label)
        snapshot(app, "listen-3-unsure")
        unsure.tap()
        XCTAssertTrue(unsure.wait(for: \.label, toEqual: before, timeout: 3))

        // To the end: it stops there rather than starting over.
        for _ in 0..<20 where !app.staticTexts["listen-done"].exists { app.buttons["listen-next"].tap() }
        XCTAssertTrue(app.staticTexts["listen-done"].waitForExistence(timeout: 3))
        sleep(1)
        snapshot(app, "listen-4-done")
        app.buttons["listen-close"].tap()
        XCTAssertTrue(listen.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["today-start"].label, goal, "listening is not studying")
    }

    func testListeningInEasyModeTheLightAndLargeText() {
        var app = launch(["-uiTestingLight", "-uiTestingGoalDone"])
        XCTAssertTrue(app.buttons["today-listen"].waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "listen-path-light")
        app.buttons["today-listen"].tap()
        XCTAssertTrue(app.staticTexts["listen-word"].waitForExistence(timeout: 5))
        sleep(4)
        snapshot(app, "listen-light")

        app = launch(["-uiTestingClassic", "-uiTestingChineseMode", "-uiTestingLight"])
        XCTAssertFalse(app.buttons["today-listen"].exists, "only once the goal is met")
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["單字", "Words"])).firstMatch.tap()
        XCTAssertTrue(app.buttons["words-listen"].waitForExistence(timeout: 5), app.debugDescription)
        snapshot(app, "listen-words-page")
        app.buttons["words-listen"].tap()
        XCTAssertTrue(app.staticTexts["listen-word"].waitForExistence(timeout: 5))
        sleep(4)
        snapshot(app, "listen-chinese")

        app = launch(["-uiTestingClassic", "-uiTestingDark", "-uiTestingGoalDone",
                      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        snapshot(app, "listen-large-home")
        let listen = app.buttons["today-listen"]
        listen.scrollIntoView(in: app, swipes: 4)
        listen.tap()
        XCTAssertTrue(app.staticTexts["listen-word"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["listen-play"].isHittable, "the keys stay on the screen")
        sleep(4)
        snapshot(app, "listen-large")
    }

    /// The reminder asked about a word: its card comes first.
    func testAReminderOpensOnItsWord() throws {
        let app = launch(["-uiTestingClassic", "-uiTestingDark"])
        // "adapt" was learned yesterday, so it is not among today's reviews.
        app.open(try XCTUnwrap(URL(string: "word7000://study?word=adapt")))
        XCTAssertTrue(app.buttons["study-show-answer"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.staticTexts["adapt"].firstMatch.waitForExistence(timeout: 3), app.debugDescription)
        snapshot(app, "reminder-word-first")
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent(name + ".png"))
    }
}
