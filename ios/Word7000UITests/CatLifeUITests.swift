import XCTest

/// The cat's life on Today: hungry by the day, fed by the word, and busy with
/// its day once it has eaten.
final class CatLifeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingSampleProgress", "-uiTestingFakePlans"]
            + (extra.contains("-uiTestingDark") ? [] : ["-uiTestingLight"]) + extra
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        return app
    }

    private func cat(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "today-mascot").firstMatch
    }

    private func check(_ extra: [String], _ expected: [String], _ name: String) {
        let app = launch(extra)
        XCTAssertTrue(cat(app).waitForExistence(timeout: 5))
        XCTAssertTrue(expected.contains(cat(app).value as? String ?? ""), "\(name): \(cat(app).value ?? "")")
        // The greeting has come and gone.
        sleep(6)
        snap(app, name)
        app.terminate()
    }

    func testItGoesHungryByTheDay() {
        check(["-uiTestingClassic", "-uiTestingAway", "2", "-uiTestingHour", "14"], ["餓了", "Hungry"], "hungry")
        check(["-uiTestingClassic", "-uiTestingAway", "4", "-uiTestingHour", "14"], ["沒力氣了", "Out of strength"], "weak")
        check(["-uiTestingClassic", "-uiTestingAway", "10", "-uiTestingHour", "14"], ["奄奄一息", "At death's door"], "faint")
        check(["-uiTestingClassic", "-uiTestingAway", "40", "-uiTestingDark", "-uiTestingHour", "14"], ["冬眠中", "Hibernating"], "hibernating-dark")
        // Easy mode has the same cat.
        check(["-uiTestingAway", "10", "-uiTestingHour", "14"], ["奄奄一息", "At death's door"], "faint-easy")
    }

    func testFedItGetsOnWithItsDay() {
        check(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHour", "14"], ["曬太陽", "Sunbathing"], "sunbathing")
        check(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHour", "19"], ["看書", "Reading"], "reading")
        check(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingDark", "-uiTestingHour", "23"], ["睡覺中", "Asleep"], "sleeping-dark")
        check(["-uiTestingClassic", "-uiTestingHour", "14"], ["還在吃", "Still eating"], "eating")
    }

    /// Two words bring it back from death's door, seen on coming home.
    func testAWordBringsItBack() {
        let app = launch(["-uiTestingClassic", "-uiTestingAway", "10", "-uiTestingHour", "14"])
        app.buttons["today-start"].tap()
        for _ in 0..<2 {
            let show = app.buttons["study-show-answer"]
            XCTAssertTrue(show.waitForExistence(timeout: 5))
            XCTAssertTrue(show.wait(for: \.isHittable, toEqual: true, timeout: 5))
            show.tap()
            let known = app.buttons["study-grade-known"]
            XCTAssertTrue(known.wait(for: \.isHittable, toEqual: true, timeout: 5))
            known.tap()
        }
        XCTAssertTrue(app.buttons["study-show-answer"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["study-close"].tap()
        XCTAssertTrue(app.buttons["today-start"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        sleep(2)
        snap(app, "thanks")
        XCTAssertTrue(["活過來了", "Back from the dead"].contains(cat(app).value as? String ?? ""), "\(cat(app).value ?? "")")
        XCTAssertTrue((app.buttons["today-cat-bowl"].value as? String ?? "").contains("2"))
    }

    /// The bowl opens the cat's page; feeding it from there starts today's words.
    func testTheBowlTellsHowItIs() {
        for (extra, name) in [(["-uiTestingAway", "10", "-uiTestingHour", "14"], "faint"),
                              (["-uiTestingGoalDone", "-uiTestingHour", "14"], "sunbathing"),
                              (["-uiTestingGoalDone", "-uiTestingHour", "19"], "reading"),
                              (["-uiTestingGoalDone", "-uiTestingDark", "-uiTestingHour", "23"], "sleeping"),
                              (["-uiTestingAway", "2", "-uiTestingHour", "8"], "hungry")] {
            let app = launch(["-uiTestingClassic"] + extra)
            let bowl = app.buttons["today-cat-bowl"]
            XCTAssertTrue(bowl.waitForExistence(timeout: 5))
            bowl.tap()
            XCTAssertTrue(app.staticTexts["cat-life-title"].waitForExistence(timeout: 5))
            sleep(1)
            snap(app, "page-\(name)")
            let feed = app.buttons["cat-life-feed"]
            XCTAssertTrue(feed.isHittable)
            feed.tap()
            if name == "hungry" {
                XCTAssertTrue(app.buttons["today-start"].waitForNonExistence(timeout: 8) || !app.buttons["today-start"].isHittable)
            } else if name != "faint" {
                XCTAssertTrue(app.staticTexts["cat-life-title"].waitForNonExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    /// Off in Settings, there is no bowl and it is well after any absence.
    func testItNeedNotGoHungry() {
        let app = launch(["-uiTestingClassic", "-uiTestingAway", "10", "-uiTestingCatNeverHungry"])
        XCTAssertTrue(cat(app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["today-cat-bowl"].exists)
        XCTAssertFalse(["奄奄一息", "At death's door"].contains(cat(app).value as? String ?? ""))
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("catlife-" + name + ".png"))
    }
}
