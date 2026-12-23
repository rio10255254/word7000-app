import XCTest

/// A speaking stage as learners get it: listen to the whole conversation, say
/// its replies one after another, act it out without the script, then use one
/// of today's words and see the stage cleared. Screenshots of each step.
final class SpeakingRoutineTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testListenRepeatActThenTodaysWord() {
        let app = launch()
        openStage(app)
        sleep(1)
        snap(app, "speak-1-listen")
        app.buttons["speaking-listen-done"].tap()

        // Every reply is said after its model, one after another.
        let record = app.buttons["shadow-record"]
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        sleep(1)
        snap(app, "speak-2-repeat")
        let micFrame = record.frame
        record.tap()
        XCTAssertTrue(app.descendants(matching: .any)["shadow-result"].firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        snap(app, "speak-2b-repeat-result")
        XCTAssertTrue(app.descendants(matching: .any)["speaking-earlier-line"].firstMatch.waitForExistence(timeout: 12), "moves on by itself")
        skipRepeating(app)

        // Then the conversation is acted out; the record key has not moved.
        let answer = app.buttons["coach-record"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        sleep(2)
        snap(app, "speak-3-act")
        XCTAssertEqual(answer.frame.midX, micFrame.midX, accuracy: 2)
        XCTAssertEqual(answer.frame.midY, micFrame.midY, accuracy: 4)
        XCTAssertFalse(app.buttons["speaking-next"].isEnabled, "Next waits for an answer")
        answer.tap()
        app.buttons["coach-record"].tap()
        let next = app.buttons["speaking-next"]
        waitEnabled(next, app)
        sleep(1)
        snap(app, "speak-3b-acted")
        next.tap()
        for _ in 2...5 {
            sleep(1)
            tapReachable(app.buttons["speaking-skip"], in: app)
        }

        // Last: one of today's words in a sentence of one's own.
        let wordRecord = app.buttons["speaking-word-record"]
        XCTAssertTrue(wordRecord.waitForExistence(timeout: 10), app.debugDescription)
        sleep(1)
        snap(app, "speak-4-todays-word")
        tapReachable(wordRecord, in: app)
        XCTAssertTrue(app.descendants(matching: .any)["speaking-word-result"].firstMatch.waitForExistence(timeout: 15), app.debugDescription)
        let finish = app.buttons["speaking-word-done"]
        waitEnabled(finish, app)
        sleep(1)
        snap(app, "speak-5-word-used")
        finish.tap()

        // Cleared, with the lines to polish; one said again counts at once.
        XCTAssertTrue(app.staticTexts["speaking-stage-result"].waitForExistence(timeout: 5))
        sleep(2)
        snap(app, "speak-6-cleared")
        let again = app.buttons["speaking-review-again-1"]
        for _ in 0..<5 where !again.isHittable { app.swipeUp() }
        sleep(1)
        snap(app, "speak-7-review")
        let before = app.staticTexts["speaking-review-heading"].label
        again.tap()
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        sleep(1)
        snap(app, "speak-8-say-again")
        record.tap()
        let heading = app.staticTexts["speaking-review-heading"]
        let fewer = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label != %@", before), object: heading)
        XCTAssertEqual(XCTWaiter.wait(for: [fewer], timeout: 20), .completed, app.debugDescription)
        sleep(1)
        snap(app, "speak-9-one-fewer")
    }

    /// Reading the example out is not using the word.
    func testReadingTheExampleAloudDoesNotCount() {
        let app = launch(["-uiTestingSpeakingCopy", "-uiTestingSpeakingAnswer"])
        openStage(app)
        app.buttons["speaking-listen-done"].tap()
        let answer = app.buttons["coach-record"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        answer.tap()
        app.buttons["coach-record"].tap()
        let next = app.buttons["speaking-next"]
        waitEnabled(next, app)
        next.tap()
        for _ in 2...5 {
            sleep(1)
            tapReachable(app.buttons["speaking-skip"], in: app)
        }
        let wordRecord = app.buttons["speaking-word-record"]
        XCTAssertTrue(wordRecord.waitForExistence(timeout: 10), app.debugDescription)
        tapReachable(wordRecord, in: app)
        XCTAssertTrue(app.descendants(matching: .any)["speaking-word-result"].firstMatch.waitForExistence(timeout: 15), app.debugDescription)
        sleep(1)
        snap(app, "speak-word-copied")
        XCTAssertFalse(app.buttons["speaking-word-done"].isEnabled, "The example read aloud does not pass")
        XCTAssertFalse(app.descendants(matching: .any)["speaking-word-credit"].firstMatch.exists)
    }

    /// Leaving halfway and coming back goes on with the same line.
    func testAStageLeftHalfwayIsPickedUp() {
        let app = launch()
        openStage(app)
        app.buttons["speaking-listen-done"].tap()
        let skip = app.buttons["shadow-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        let first = app.staticTexts["shadow-partner-line"].label
        skip.tap()
        let line = app.staticTexts["shadow-partner-line"]
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label != %@", first), object: line)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 10), .completed)
        let second = line.label
        app.buttons["speaking-close"].tap()
        let speaking = app.buttons["today-speaking"]
        XCTAssertTrue(speaking.waitForExistence(timeout: 5))
        speaking.tap()
        XCTAssertTrue(line.waitForExistence(timeout: 10), app.debugDescription)
        snap(app, "speak-resumed")
        XCTAssertFalse(app.buttons["speaking-listen-done"].exists, "No listening again")
        XCTAssertEqual(line.label, second)
    }

    /// The record key breathes until it has been used once, in
    /// place of a line that says so.
    func testTheRecordKeyBreathesUntilItIsUsed() {
        let app = launch(["-uiTestingDemos"])
        openStage(app)
        app.buttons["speaking-listen-done"].tap()
        let record = app.buttons["shadow-record"]
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        let halo = app.descendants(matching: .any)["invitation"].firstMatch
        XCTAssertTrue(halo.waitForExistence(timeout: 10), app.debugDescription)
        snap(app, "demo-record-key")
        record.tap()
        XCTAssertTrue(app.descendants(matching: .any)["shadow-result"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(halo.exists)
        skipRepeating(app)

        // Answering has its own keys, shown once too.
        let answer = app.buttons["coach-record"]
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        XCTAssertTrue(halo.waitForExistence(timeout: 10), app.debugDescription)
        snap(app, "demo-answer-key")
        answer.tap()
        app.buttons["coach-record"].tap()
        waitEnabled(app.buttons["speaking-next"], app)
        // The pencil beside the words just heard puts them up for editing.
        let pencil = app.buttons["coach-edit-answer"]
        XCTAssertTrue(pencil.waitForExistence(timeout: 5), app.debugDescription)
        snap(app, "demo-edit-answer")
        pencil.tap()
        XCTAssertTrue(app.buttons["coach-keyboard-done"].waitForExistence(timeout: 5))
        XCTAssertFalse(pencil.exists)
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingSampleProgress", "-uiTestingFakePlans",
                               "-uiTestingRecording", "-uiTestingSpeakingRoutine"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        return app
    }

    private func openStage(_ app: XCUIApplication) {
        let speaking = app.buttons["today-speaking"]
        XCTAssertTrue(speaking.waitForExistence(timeout: 5))
        speaking.tap()
        XCTAssertTrue(app.buttons["speaking-listen-done"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["speaking-listen-play"].exists)
    }

    private func skipRepeating(_ app: XCUIApplication) {
        let skip = app.buttons["shadow-skip"], question = app.staticTexts["speaking-question"]
        for _ in 0..<12 where !question.exists {
            if skip.exists, skip.isEnabled, skip.isHittable { skip.tap() }
            _ = question.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(question.exists, app.debugDescription)
    }

    private func waitEnabled(_ element: XCUIElement, _ app: XCUIApplication) {
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 10), .completed, app.debugDescription)
    }

    /// Scrolls until the control can be tapped (small phones), then taps it.
    private func tapReachable(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
        element.tap()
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
