import XCTest

/// WordCat Next: the first launch. Learn English; who you are (high school
/// year 2); the exam (學測, already suggested); what to get better at
/// (spelling and speaking); the daily goal; the level test answered to the
/// end (no spelling on the first launch); the cat working it out; and the result with
/// the plan. Starting from it opens the first cards. Screenshots of each scene.
final class OnboardingLabTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testProfileLevelTestAndPlan() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingOnboarding", "-uiTestingLight", "-uiTestingFakePlans", "-uiTestingLabOnboarding"]
        app.launch()

        let english = app.buttons["welcome-learn-english"]
        XCTAssertTrue(english.waitForExistence(timeout: 10), app.debugDescription)
        snap(app, "welcome-01-language")
        english.tap()

        let stage = app.buttons["welcome-stage-senior2"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        sleep(1)
        snap(app, "welcome-02-stage")
        stage.tap()

        // The exam most in year 2 prepare for is already picked.
        let gsat = app.buttons["welcome-exam-gsat"]
        XCTAssertTrue(gsat.waitForExistence(timeout: 5))
        XCTAssertTrue(gsat.isSelected, "high school suggests the 學測")
        sleep(1)
        snap(app, "welcome-03-exam")
        gsat.tap()

        let spelling = app.buttons["welcome-focus-spelling"]
        XCTAssertTrue(spelling.waitForExistence(timeout: 5))
        spelling.tap()
        app.buttons["welcome-focus-speaking"].tap()
        sleep(1)
        snap(app, "welcome-04-focus")
        app.buttons["welcome-focus-next"].tap()

        // One answer, so a tap moves on, as on every one-answer question.
        let goal = app.buttons["welcome-goal-20"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["welcome-next"].exists, "no Next button on a one-answer question")
        snap(app, "welcome-05-goal")
        goal.tap()

        // The daily reminder is asked about near the start, with a preview.
        let allow = app.buttons["welcome-notify-allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["welcome-notify-preview"].exists)
        sleep(1)
        snap(app, "welcome-05b-notify")
        allow.tap()

        let begin = app.buttons["welcome-test-start"]
        XCTAssertTrue(begin.waitForExistence(timeout: 5))
        sleep(1)
        snap(app, "welcome-06-test-intro")
        begin.tap()

        // The level test: the first option, or "don't know", in turn.
        let unknown = app.buttons["welcome-test-unknown"]
        XCTAssertTrue(unknown.waitForExistence(timeout: 10), app.debugDescription)
        sleep(1)
        snap(app, "welcome-07-test")
        let result = app.descendants(matching: .any)["welcome-result"]
        let thinking = app.descendants(matching: .any)["welcome-thinking"]
        var asked = 0
        // Until the test hands over to the cat working it out (or the result).
        while asked < 16, !thinking.exists, !result.exists, unknown.waitForExistence(timeout: 3) {
            if asked % 3 == 2 {
                unknown.tap()
            } else {
                let option = app.buttons["welcome-test-option-0"]
                XCTAssertTrue(option.waitForExistence(timeout: 5))
                option.tap()
                if asked == 1 { snap(app, "welcome-08-test-answered") }
            }
            asked += 1
            _ = thinking.waitForExistence(timeout: 1.5)
        }
        // The full adaptive test, then straight to the plan: no spelling on the first launch.
        XCTAssertGreaterThanOrEqual(asked, 8)
        XCTAssertLessThanOrEqual(asked, 15)
        XCTAssertFalse(app.textFields["welcome-spell-input"].exists)

        // The cat works it out, then the result and the plan.
        XCTAssertTrue(result.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.descendants(matching: .any)["welcome-result-estimate"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["welcome-plan"].exists)
        sleep(2)
        snap(app, "welcome-11-result")
        app.swipeUp()
        sleep(1)
        snap(app, "welcome-12-plan")

        let start = app.buttons["welcome-start"]
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        start.tap()
        // Last, when the simulator only has a standard voice: how to get the
        // natural one, then on.
        let later = app.buttons["welcome-voice-done"]
        if later.waitForExistence(timeout: 4) {
            XCTAssertTrue(app.descendants(matching: .any)["welcome-voice-steps"].exists
                          || app.descendants(matching: .any)["welcome-voice-switched"].exists, app.debugDescription)
            snap(app, "welcome-12b-voice")
            later.tap()
        }
        XCTAssertTrue(app.buttons["study-show-answer"].waitForExistence(timeout: 10))
        snap(app, "welcome-13-first-cards")
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] {
            let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
        }
    }
}
