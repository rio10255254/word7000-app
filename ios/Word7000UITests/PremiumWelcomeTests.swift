import XCTest

/// Buying Premium ends on its welcome, wherever the paywall was opened. An
/// offer shown only to free learners used to vanish the moment the purchase
/// went through, taking its paywall, and the welcome, with it.
final class PremiumWelcomeTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testBuyingFromAWordsOfferEndsOnTheWelcome() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingSampleProgress",
                               "-uiTestingFakePlans", "-uiTestingFakePurchase", "-uiTestingUpsell"]
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))

        // A word's page offers Silly Cat's explanation to a free learner.
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["單字", "Words"])).firstMatch.tap()
        XCTAssertTrue(app.buttons["words-scan"].waitForExistence(timeout: 5))
        app.cells.element(boundBy: 2).tap()
        let offer = app.buttons["plus-upsell-smartAI"]
        for _ in 0..<4 where !offer.exists { app.swipeUp() }
        XCTAssertTrue(offer.waitForExistence(timeout: 5), app.debugDescription)
        offer.tap()

        let subscribe = app.buttons["paywall-subscribe"]
        XCTAssertTrue(subscribe.waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<3 where !subscribe.isHittable { app.swipeUp() }
        subscribe.tap()

        // The welcome shows, and stays until it is closed.
        let start = app.buttons["plus-welcome-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), app.debugDescription)
        sleep(2)
        XCTAssertTrue(start.exists, "the welcome stays up after the offer behind it goes")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "plus-welcome-after-offer"
        attachment.lifetime = .keepAlways
        add(attachment)
        start.tap()
        // Before anything goes to the third-party AI, a question of its own:
        // who gets what, with Allow and Don't Allow (App Review 5.1.1, 5.1.2).
        let allow = app.buttons["cloud-consent-allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["cloud-consent-decline"].exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Anthropic'")).firstMatch.exists,
                      "the question names who the data goes to")
        let question = XCTAttachment(screenshot: app.screenshot())
        question.name = "plus-welcome-cloud-consent"
        question.lifetime = .keepAlways
        add(question)
        snapshot(app, "cloud-consent")
        app.swipeDown()
        XCTAssertTrue(allow.exists, "the question waits for an answer")
        app.buttons["cloud-consent-decline"].tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
        // Back on the word, the offer has given way.
        XCTAssertFalse(app.buttons["plus-upsell-smartAI"].exists)
    }

    /// A locked key leads to the paywall; bought there, what it was tapped
    /// for opens by itself.
    func testBuyingFromTheLockedMockExamOpensIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingSampleProgress", "-uiTestingTrialExpired",
                               "-uiTestingFakePlans", "-uiTestingFakePurchase"]
        app.launch()
        let recap = app.buttons["plus-recap-later"]
        if recap.waitForExistence(timeout: 10) { recap.tap() }
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        app.openPractice("practice-mock")

        // Closed unbought: back where the learner was, and no exam.
        let subscribe = app.buttons["paywall-subscribe"]
        XCTAssertTrue(subscribe.waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["paywall-close"].tap()
        XCTAssertTrue(subscribe.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["exam-option-0"].waitForExistence(timeout: 2))

        app.openPractice("practice-mock")
        XCTAssertTrue(subscribe.waitForExistence(timeout: 10), app.debugDescription)
        subscribe.tap()
        let start = app.buttons["plus-welcome-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), app.debugDescription)
        start.tap()
        let decline = app.buttons["cloud-consent-decline"]
        if decline.waitForExistence(timeout: 5) { decline.tap() }
        XCTAssertTrue(app.buttons["exam-option-0"].waitForExistence(timeout: 10), app.debugDescription)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent(name + ".png"))
    }
}
