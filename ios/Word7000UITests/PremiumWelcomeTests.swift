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
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
        // Back on the word, the offer has given way.
        XCTAssertFalse(app.buttons["plus-upsell-smartAI"].exists)
    }
}
