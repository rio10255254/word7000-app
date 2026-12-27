import XCTest

/// The first day back after a break: a welcome and five easy cards instead of
/// a zero-day streak. And the kinder moments of a study round.
final class ComingBackTests: XCTestCase {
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

    private func showsAnswerKey(_ app: XCUIApplication) -> Bool {
        let key = app.buttons["study-show-answer"]
        return key.waitForExistence(timeout: 5) && key.wait(for: \.isHittable, toEqual: true, timeout: 5)
    }

    private func grade(_ app: XCUIApplication, known: Bool) {
        XCTAssertTrue(showsAnswerKey(app), app.debugDescription)
        app.buttons["study-show-answer"].tap()
        let key = app.buttons[known ? "study-grade-known" : "study-grade-review"]
        XCTAssertTrue(key.wait(for: \.isHittable, toEqual: true, timeout: 5))
        key.tap()
    }

    func testTheFirstDayBackWarmsUpWithFiveCards() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark", "-uiTestingAway", "6"])
        XCTAssertTrue(app.staticTexts["today-welcome-back"].waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "back-1-home")
        XCTAssertTrue(app.buttons["today-start"].label.contains("5"), app.buttons["today-start"].label)
        app.buttons["today-start"].tap()

        // Left after two cards, the rest wait on Today's button.
        grade(app, known: true)
        grade(app, known: true)
        XCTAssertTrue(showsAnswerKey(app))
        app.buttons["study-close"].tap()
        XCTAssertTrue(app.buttons["today-start"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(app.staticTexts["today-welcome-back"].exists, "the welcome is over once a card is done")
        snapshot(app, "back-2-partway")
        app.buttons["today-start"].tap()
        XCTAssertTrue(app.staticTexts["study-position"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("3 / 5"), app.staticTexts["study-position"].label)
        for _ in 0..<3 { grade(app, known: true) }

        XCTAssertTrue(app.buttons["warm-up-done"].waitForExistence(timeout: 5), app.debugDescription)
        sleep(2)
        snapshot(app, "back-3-done")
        XCTAssertTrue(app.buttons["warm-up-more"].label.contains("15"), app.buttons["warm-up-more"].label)
        app.buttons["warm-up-done"].tap()
        XCTAssertTrue(app.buttons["today-start"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        sleep(1)
        snapshot(app, "back-4-home-after")
        // Going on is today's set, as on any day.
        app.buttons["today-start"].tap()
        XCTAssertTrue(showsAnswerKey(app))
        XCTAssertFalse(app.staticTexts["study-position"].label.hasSuffix("/ 5"))
    }

    func testTheWelcomeInEasyModeAndByDay() {
        var app = launch(["-uiTestingLight", "-uiTestingAway", "20"])
        XCTAssertTrue(app.buttons["today-start"].label.contains("5"), app.buttons["today-start"].label)
        sleep(1)
        snapshot(app, "back-path-light")
        app = launch(["-uiTestingClassic", "-uiTestingLight", "-uiTestingChineseMode", "-uiTestingAway", "20"])
        sleep(1)
        snapshot(app, "back-classic-light-english")
    }

    func testTheWelcomeAtVeryLargeText() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark", "-uiTestingAway", "6",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        sleep(1)
        snapshot(app, "back-large-text")
        app.buttons["today-start"].tap()
        for _ in 0..<5 { grade(app, known: true) }
        let done = app.buttons["warm-up-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "back-large-text-done")
        done.scrollIntoView(in: app, swipes: 4)
        done.tap()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 5))
    }

    /// The third card whose speaker is tapped offers to read every card, once.
    func testReadingAloudIsOfferedOnceAfterThreeCards() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark"])
        app.buttons["today-start"].tap()
        let speaker = app.buttons.matching(NSPredicate(format: "label IN %@", ["發音", "Pronounce", "停止播放", "Stop audio"])).firstMatch
        let yes = app.buttons["read-aloud-yes"]
        for card in 1...3 {
            XCTAssertTrue(showsAnswerKey(app))
            XCTAssertFalse(yes.exists, "too early on card \(card)")
            speaker.tap()
            if card < 3 { grade(app, known: true) }
        }
        XCTAssertTrue(yes.waitForExistence(timeout: 3), app.debugDescription)
        sleep(1)
        snapshot(app, "read-aloud-offer")
        yes.tap()
        XCTAssertTrue(yes.waitForNonExistence(timeout: 3))
        grade(app, known: true)
        XCTAssertTrue(showsAnswerKey(app))
        speaker.tap()
        XCTAssertFalse(yes.waitForExistence(timeout: 1), "asked only once")
    }

    /// Three misses in a row, and the cat stops teasing.
    func testTheCatTurnsKindAfterThreeMisses() {
        let app = launch(["-uiTestingClassic", "-uiTestingDark"])
        app.buttons["today-start"].tap()
        for _ in 0..<3 { grade(app, known: false) }
        let kind = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@",
                                                                        "慢慢來", "沒關係，等一下", "不急著背")).firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 2), app.debugDescription)
        snapshot(app, "cat-kind")
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent(name + ".png"))
    }
}
