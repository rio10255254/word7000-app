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

    /// Not fed yet: it goes on with its morning, asks in the evening, and in
    /// the small hours is simply asleep. In the rain it stays in and listens.
    func testItsDay() {
        let waiting = ["-uiTestingClassic", "-uiTestingAway", "1"]
        check(waiting + ["-uiTestingHour", "8"], ["伸懶腰", "Stretching"], "morning")
        check(waiting + ["-uiTestingHour", "13"], ["等你餵", "Waiting for dinner"], "mealtime")
        check(waiting + ["-uiTestingHour", "18"], ["拍碗抗議中", "Banging the bowl"], "evening")
        check(waiting + ["-uiTestingHour", "3", "-uiTestingDark"], ["睡覺中", "Asleep"], "small-hours-dark")
        check(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHour", "14", "-uiTestingCatDate", "2026-01-08"],
              ["聽雨", "Listening to the rain"], "rain")
    }

    /// The word it brings: one tap, turned over, and it counts as a bite.
    func testItBringsAWord() {
        for dark in [false, true] {
            let app = launch(["-uiTestingClassic", "-uiTestingCatWord", "-uiTestingHour", "14"] + (dark ? ["-uiTestingDark"] : []))
            let bowl = app.buttons["today-cat-bowl"]
            XCTAssertTrue(bowl.waitForExistence(timeout: 5))
            let before = bowl.value as? String
            sleep(2)
            snap(app, "word-brought" + (dark ? "-dark" : ""))
            app.buttons["today-mascot"].tap()
            let show = app.buttons["cat-word-show"]
            let opened = show.waitForExistence(timeout: 8)
            if !opened { snap(app, "word-missing" + (dark ? "-dark" : "")) }
            XCTAssertTrue(opened, app.debugDescription)
            sleep(1)
            snap(app, "word" + (dark ? "-dark" : ""))
            show.tap()
            let known = app.buttons["cat-word-known"]
            XCTAssertTrue(known.wait(for: \.isHittable, toEqual: true, timeout: 5))
            sleep(1)
            snap(app, "word-turned" + (dark ? "-dark" : ""))
            known.tap()
            XCTAssertTrue(known.waitForNonExistence(timeout: 5))
            sleep(1)
            snap(app, "word-answered" + (dark ? "-dark" : ""))
            XCTAssertNotEqual(bowl.value as? String, before)
            // Once a day: the next tap is a chat again.
            app.buttons["today-mascot"].tap()
            XCTAssertFalse(show.waitForExistence(timeout: 2))
            app.terminate()
        }
    }

    /// Ninety days together: what it has brought stands about its room.
    func testItsRoomFillsUp() {
        for (extra, name) in [(["-uiTestingHour", "14"], "gifts"),
                              (["-uiTestingHour", "14", "-uiTestingCatDate", "2026-01-08", "-uiTestingDark"], "gifts-rain")] {
            let app = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingCatGifts"] + extra)
            sleep(2)
            snap(app, "\(name)-today")
            app.buttons["today-cat-bowl"].tap()
            let bond = app.staticTexts["cat-life-bond"]
            XCTAssertTrue(bond.waitForExistence(timeout: 5))
            XCTAssertTrue(bond.label.contains("一起念了") || bond.label.contains("together"), bond.label)
            sleep(1)
            snap(app, "page-\(name)")
            app.terminate()
        }
    }

    /// A paw print opens its diary at that day; from there, day by day, and
    /// back to today.
    func testItsDiary() {
        for (extra, name) in [(["-uiTestingHistoryData"], ""), (["-uiTestingHistoryData", "-uiTestingDark"], "-dark"),
                              (["-uiTestingHistoryData", "-uiTestingChineseMode"], "-en"),
                              (["-uiTestingAway", "9"], "-away")] {
            let app = launch(["-uiTestingClassic", "-uiTestingHour", "14"] + extra)
            app.buttons["today-cat-bowl"].tap()
            let title = app.staticTexts["cat-life-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            sleep(1)
            snap(app, "diary-closed\(name)")
            // Monday is 0, as on the page.
            let today = (Calendar(identifier: .gregorian).component(.weekday, from: Date()) + 5) % 7
            app.buttons["cat-day-\(today)"].tap()
            let entry = app.staticTexts["cat-diary"]
            XCTAssertTrue(entry.waitForExistence(timeout: 3))
            XCTAssertTrue(title.waitForNonExistence(timeout: 3))
            XCTAssertFalse(app.buttons["cat-diary-after"].exists, "tomorrow is not written yet")
            var seen: Set<String> = [entry.label]
            for day in 1...9 {
                app.buttons["cat-diary-before"].tap()
                sleep(1)
                XCTAssertTrue(entry.exists)
                seen.insert(entry.label)
                if day < 4 || day > 7 { snap(app, "diary\(name)-\(day)") }
            }
            XCTAssertGreaterThan(seen.count, 2, "\(seen)")
            app.buttons["cat-diary-after"].tap()
            let back = app.buttons["cat-diary-close"]
            XCTAssertTrue(back.isHittable)
            back.tap()
            XCTAssertTrue(title.waitForExistence(timeout: 3))
            XCTAssertTrue(app.buttons["cat-life-feed"].isHittable)
            app.terminate()
        }
    }

    /// One of its things is tapped: it goes and uses it, and says so. Lying in
    /// the sun it gets up for that; fast asleep, it does not.
    func testItUsesItsThings() {
        let app = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingHour", "14"])
        app.buttons["today-cat-bowl"].tap()
        XCTAssertTrue(app.staticTexts["cat-life-title"].waitForExistence(timeout: 5))
        sleep(1)
        for (id, lines) in [("yarn", ["是它先動的。", "這叫運動。你也該試試。"]), ("grass", ["沙拉。我有在控制體重。", "長回來了。像你忘掉的字。"]),
                            ("leaf", ["還在。我每天都有檢查。", "聞起來像那天。"]), ("photo", ["那天你背得不錯。我有修圖。", "你在左邊。小小的那個。"])] {
            let thing = app.buttons["cat-room-\(id)"]
            XCTAssertTrue(thing.isHittable, id)
            thing.tap()
            snap(app, "using-\(id)")
            let said = app.staticTexts.matching(NSPredicate(format: "label IN %@", lines)).firstMatch
            XCTAssertTrue(said.waitForExistence(timeout: 8), "\(id): \(app.staticTexts.allElementsBoundByIndex.map(\.label))")
            sleep(4)
        }
        app.terminate()
        let asleep = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingHour", "23"])
        asleep.buttons["today-cat-bowl"].tap()
        XCTAssertTrue(asleep.buttons["cat-room-yarn"].waitForExistence(timeout: 5))
        sleep(1)
        asleep.buttons["cat-room-yarn"].tap()
        XCTAssertTrue(asleep.staticTexts["別吵。快夢到重點了。"].waitForExistence(timeout: 4))
        snap(asleep, "using-asleep")
        asleep.terminate()
    }

    /// A day that is kept: a hat on every cat, lights along the window.
    func testItKeepsTheFestivals() {
        for (date, name) in [("2026-12-25", "christmas"), ("2026-02-17", "lunar")] {
            let app = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingHour", "19", "-uiTestingCatDate", date])
            sleep(2)
            snap(app, "festival-\(name)-today")
            app.buttons["today-cat-bowl"].tap()
            XCTAssertTrue(app.staticTexts["cat-life-title"].waitForExistence(timeout: 5))
            sleep(1)
            snap(app, "festival-\(name)")
            app.terminate()
        }
    }

    /// Someone new is told what the bowl is for, once.
    func testTheBowlIsExplained() {
        let app = launch(["-uiTestingClassic", "-uiTestingCatHello", "-uiTestingHour", "9"])
        sleep(2)
        snap(app, "hello")
        app.buttons["today-cat-bowl"].tap()
        XCTAssertTrue(app.staticTexts["cat-life-title"].waitForExistence(timeout: 5))
    }

    /// Its home: things tried out in the room, paid for with dried fish, put
    /// away and put back.
    func testItsHomeIsDoneUp() {
        for (extra, name) in [(["-uiTestingHour", "14"], ""), (["-uiTestingHour", "19", "-uiTestingDark"], "-dark")] {
            let app = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingCatFish"] + extra)
            sleep(2)
            snap(app, "home-tip\(name)")
            app.buttons["today-cat-bowl"].tap()
            XCTAssertTrue(app.buttons["cat-life-home"].waitForExistence(timeout: 5))
            app.buttons["cat-life-home"].tap()
            let done = app.buttons["cat-home-done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            sleep(1)
            XCTAssertTrue(done.isHittable, "fits this phone")
            snap(app, "home\(name)")
            // Still to come: how long, and nothing about what.
            app.buttons["cat-item-bell"].tap()
            XCTAssertTrue(app.staticTexts["cat-home-note"].waitForExistence(timeout: 3))
            snap(app, "home-coming\(name)")
            for id in ["post", "cactus", "bow"] {
                let item = app.buttons["cat-item-\(id)"]
                item.tap()
                let buy = app.buttons["cat-home-buy"]
                XCTAssertTrue(buy.waitForExistence(timeout: 3), id)
                sleep(1)
                if id == "post" { snap(app, "home-trying\(name)") }
                buy.tap()
                XCTAssertTrue(done.waitForExistence(timeout: 3), id)
                XCTAssertTrue(["擺出來了", "On show"].contains(item.value as? String ?? ""), "\(id): \(item.value ?? "")")
                if id == "post" { snap(app, "home-bought\(name)") }
            }
            sleep(6)
            snap(app, "home-full\(name)")
            // What it gave comes back in place of what was bought, and a place can be left bare.
            app.buttons["cat-item-leaf"].tap()
            XCTAssertTrue(["收起來了", "Put away"].contains(app.buttons["cat-item-cactus"].value as? String ?? ""))
            app.buttons["cat-item-bow"].tap()
            XCTAssertTrue(["收起來了", "Put away"].contains(app.buttons["cat-item-bow"].value as? String ?? ""))
            sleep(1)
            snap(app, "home-mixed\(name)")
            done.tap()
            XCTAssertTrue(app.staticTexts["cat-life-title"].waitForExistence(timeout: 3))
            app.terminate()
        }
    }

    /// Not enough fish yet: it can be tried out, and says what is missing. In
    /// English and in the largest ordinary type everything still fits.
    func testAHomeOutOfReach() {
        for (extra, name) in [([], "poor"), (["-uiTestingChineseMode"], "poor-en"),
                              (["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"], "poor-large")] {
            let app = launch(["-uiTestingClassic", "-uiTestingHour", "14"] + extra)
            app.buttons["today-cat-bowl"].tap()
            XCTAssertTrue(app.buttons["cat-life-home"].waitForExistence(timeout: 5))
            sleep(1)
            snap(app, "page-\(name)")
            app.buttons["cat-life-home"].tap()
            let post = app.buttons["cat-item-post"]
            XCTAssertTrue(post.waitForExistence(timeout: 5))
            sleep(1)
            post.tap()
            XCTAssertTrue(app.staticTexts["cat-home-note"].waitForExistence(timeout: 3))
            XCTAssertFalse(app.buttons["cat-home-buy"].exists)
            sleep(1)
            snap(app, "home-\(name)")
            app.terminate()
        }
    }

    /// From the Me tab too, bowl or no bowl.
    func testItsHomeFromMe() {
        let app = launch(["-uiTestingClassic", "-uiTestingHour", "14", "-uiTestingCatNeverHungry"])
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        let row = app.buttons["me-cat-home"]
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        snap(app, "me-row")
        row.tap()
        XCTAssertTrue(app.staticTexts["cat-life-title"].waitForExistence(timeout: 5))
        sleep(1)
        snap(app, "page-no-bowl")
        app.buttons["cat-life-feed"].tap()
        XCTAssertTrue(app.staticTexts["cat-life-title"].waitForNonExistence(timeout: 5))
    }

    /// Someone it knows comes in: it walks over, then puts out what is new.
    /// Shot as fast as the simulator goes, to look over by eye.
    func testItComesOver() {
        let app = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingCatGifts",
                          "-uiTestingCatVisit", "-uiTestingHour", "12"])
        app.buttons["today-cat-bowl"].tap()
        for index in 0..<26 {
            snap(XCUIScreen.main.screenshot(), String(format: "visit-%02d", index))
        }
        app.terminate()
        // And it says so, once they stand there.
        let again = launch(["-uiTestingClassic", "-uiTestingGoalDone", "-uiTestingHistoryData", "-uiTestingCatGifts",
                            "-uiTestingCatVisit", "-uiTestingHour", "12"])
        again.buttons["today-cat-bowl"].tap()
        XCTAssertTrue(again.staticTexts["我佈置了一下。給你看的。"].waitForExistence(timeout: 15))
        snap(again, "visit-unpacked")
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

    private func snap(_ app: XCUIApplication, _ name: String) { snap(app.screenshot(), name) }

    private func snap(_ shot: XCUIScreenshot, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: directory.appendingPathComponent("catlife-" + name + ".png"))
    }
}
