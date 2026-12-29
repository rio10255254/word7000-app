import XCTest

final class ExperienceTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    override func tearDown() {
        let app = XCUIApplication()
        if app.state == .runningForeground { snapshot(app, "experience-" + name.components(separatedBy: " ").last!.replacingOccurrences(of: "]", with: "")) }
        super.tearDown()
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingSampleProgress", "-uiTestingFakePlans"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        return app
    }

    private func waitForReadyCard(_ app: XCUIApplication) {
        let button = app.buttons["study-show-answer"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: button)
        // The card's arrival can take a few seconds on a busy iOS 27 simulator,
        // especially right after a relaunch (run 376 needed more than 5).
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }

    func testRapidGradeAndBothSwipeDirections() {
        let app = launch()
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        // The card's own identifier covers its children, so find the chip by its text.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label IN %@", ["新字", "還不熟", "已會"])).firstMatch.exists)
        app.buttons["study-show-answer"].tap()
        app.buttons["study-grade-known"].doubleTap()
        waitForReadyCard(app)
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("2 /"))
        app.scrollViews["study-card"].swipeLeft()
        waitForReadyCard(app)
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("3 /"))
        app.scrollViews["study-card"].swipeRight()
        waitForReadyCard(app)
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("4 /"))
    }

    /// A screen's first tip dims everything and stays until "Got it":
    /// nothing is half covered and it does not slip away unread.
    func testCatTipDimsTheScreenUntilGotIt() {
        let app = launch(["-uiTestingTips"])
        app.buttons["today-start"].tap()
        let tip = app.descendants(matching: .any)["cat-tip-study"].firstMatch
        XCTAssertTrue(tip.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        snapshot(app, "cat-tip-coach-mark")
        // Still there well after the old banner would have gone.
        sleep(9)
        XCTAssertTrue(tip.exists, "the tip waits for the learner")
        app.buttons["cat-tip-close"].tap()
        XCTAssertTrue(tip.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["study-show-answer"].waitForExistence(timeout: 5))
    }

    /// The first card shows what it does instead of saying it: its corner
    /// lifts until the learner has turned one, and only then does it lean both ways.
    func testCardShowsHowToTapThenHowToSwipe() {
        let app = launch(["-uiTestingTips", "-uiTestingDemos"])
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        let corner = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "點卡片看答案")).firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout: 10), app.debugDescription)
        sleep(2)
        snapshot(app, "card-tap-hint")
        app.scrollViews["study-card"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        XCTAssertTrue(app.buttons["study-grade-known"].waitForExistence(timeout: 5))
        for n in 1...5 { snapshot(app, "card-swipe-demo-\(n)") }
        sleep(3)
        XCTAssertFalse(corner.exists)
        app.buttons["study-grade-known"].tap()
        waitForReadyCard(app)
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("2 /"))
        sleep(4)
        XCTAssertFalse(corner.exists, "tapped once: the corner stays down")
    }

    /// The card turns over about its middle, a card not known yet is said to
    /// come again, and today's paw is on the week's stamp card.
    func testCardTurnsOverAndTodayGetsItsPaw() {
        let app = launch(["-uiTestingSlowTurn"])
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        app.buttons["study-show-answer"].tap()
        for n in 1...6 { snapshot(app, "card-turn-\(n)") }
        XCTAssertTrue(app.buttons["study-grade-review"].waitForExistence(timeout: 5))
        sleep(6)
        snapshot(app, "card-turned")
        app.buttons["study-grade-review"].tap()
        waitForReadyCard(app)
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("2 /"))
        app.buttons["study-close"].tap()
        let streak = app.buttons["today-streak"]
        XCTAssertTrue(streak.waitForExistence(timeout: 10))
        streak.tap()
        sleep(2)
        snapshot(app, "week-paws")
    }

    /// The same corner on the other card: rounded leather, in the dark.
    func testCardCornerLiftsInTheDarkLeatherStyle() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingDark", "-uiTestingLeather", "-uiTestingSampleProgress",
                               "-uiTestingFakePlans", "-uiTestingDemos"]
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        let corner = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "點卡片看答案")).firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout: 10), app.debugDescription)
        sleep(2)
        snapshot(app, "card-tap-hint-dark-leather")
    }

    /// The calendar opens its last practised day by itself, then closes it.
    func testCalendarShowsThatItsDaysOpen() {
        let app = launch(["-uiTestingDemos"])
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        app.buttons["study-show-answer"].tap()
        app.buttons["study-grade-known"].tap()
        waitForReadyCard(app)
        app.buttons["study-close"].tap()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        let detail = app.descendants(matching: .any)["me-calendar-detail"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10), app.debugDescription)
        snapshot(app, "demo-calendar-day")
        XCTAssertTrue(detail.waitForNonExistence(timeout: 20))
    }

    /// A round of the missed words, opened with today's set half done,
    /// plays the missed words (it used to be swapped back to today's set the
    /// moment it opened); Today's button then brings today's set back.
    func testMissedWordsRoundIsNotSwappedForTodaysSet() {
        let app = launch(["-uiTestingRoutine"])
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        XCTAssertTrue(app.descendants(matching: .any)["routine-steps"].firstMatch.exists, "today's set has its steps")
        app.buttons["study-show-answer"].tap()
        let known = app.buttons["study-grade-known"]
        XCTAssertTrue(known.waitForExistence(timeout: 5))
        known.tap()
        app.buttons["study-close"].tap()

        app.openPractice("practice-missed")
        XCTAssertTrue(app.staticTexts["study-position"].waitForExistence(timeout: 5), "the missed words, counted on their own")
        XCTAssertFalse(app.descendants(matching: .any)["routine-steps"].firstMatch.exists, "not today's set")
        snapshot(app, "missed-round")
        app.buttons["study-close"].tap()

        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["今天", "Today"])).firstMatch.tap()
        let start = app.buttons["today-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.descendants(matching: .any)["routine-steps"].firstMatch.waitForExistence(timeout: 5), "today's set comes back")
    }

    func testAutoRevealShowsAnswersWithoutATap() {
        let app = launch()
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        let toggle = app.descendants(matching: .any)["study-auto-reveal"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertTrue(app.buttons["study-grade-known"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["study-show-answer"].exists)
        app.buttons["study-grade-known"].tap()
        // The next card arrives already answered, and the choice outlives the card.
        let known = app.buttons["study-grade-known"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: known)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed)
        XCTAssertTrue(app.staticTexts["study-position"].label.hasPrefix("2 /"))
        XCTAssertFalse(app.buttons["study-show-answer"].exists)
        toggle.tap()
        waitForReadyCard(app)
    }

    func testStudyResumesAfterRelaunch() {
        let app = launch()
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        app.buttons["study-show-answer"].tap()
        app.buttons["study-grade-known"].tap()
        waitForReadyCard(app)
        let prompt = app.staticTexts["study-prompt"].label
        let position = app.staticTexts["study-position"].label
        app.closeAfterSaving()
        app.launchArguments = ["-uiTestingLight", "-uiTestingFakePlans"]
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        app.buttons["today-start"].tap()
        waitForReadyCard(app)
        XCTAssertEqual(app.staticTexts["study-prompt"].label, prompt)
        XCTAssertEqual(app.staticTexts["study-position"].label, position)
    }

    func testQuizLengthAndPersistentNextAction() {
        let app = launch()
        app.openPractice("practice-meaning")
        XCTAssertTrue(app.buttons["quiz-start"].waitForExistence(timeout: 5))
        app.buttons["quiz-question-count-1"].tap()
        app.buttons["quiz-start"].tap()
        XCTAssertTrue(app.buttons["quiz-option-0"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 / 20"].exists)
        app.buttons["quiz-option-0"].tap()
        XCTAssertTrue(app.buttons["quiz-next"].waitForExistence(timeout: 5))
        app.buttons["quiz-next"].tap()
        XCTAssertTrue(app.staticTexts["2 / 20"].waitForExistence(timeout: 5))
        app.buttons["quiz-close"].tap()
        app.openPractice("practice-meaning")
        XCTAssertTrue(app.buttons["quiz-question-count-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["quiz-question-count-1"].isSelected, "20 questions is remembered")
    }

    func testExamUsesConciseOptionsAndCanBeSubmittedOnSmallScreens() {
        let app = launch()
        app.openPractice("practice-mock")
        let first = app.buttons["exam-option-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        for index in 0..<4 {
            XCTAssertFalse(app.buttons["exam-option-\(index)"].label.contains("；"))
        }
        first.tap()
        XCTAssertTrue(app.staticTexts["exam-position"].label.hasPrefix("2 /"))
        app.buttons["exam-submit"].tap()
        // Questions are left: Submit asks once.
        let confirm = app.buttons["exam-submit-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["exam-summary"].waitForExistence(timeout: 5))
        snapshot(app, "exam-results-small-screen")
    }

    /// The spelling round of the Practice tab: the letters stand in the
    /// sentence's gap, and the keyboard stays up from one word to the next.
    func testSpellingRoundIsWrittenInTheSentence() {
        let app = launch()
        app.openPractice("practice-spell")
        let input = app.textFields["cloze-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10), app.debugDescription)
        let sentence = app.staticTexts["cloze-sentence"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        for round in 0..<2 {
            let answer = sentence.value as? String ?? ""
            XCTAssertFalse(answer.isEmpty)
            input.typeText(String(answer.prefix(2)))
            if round == 0 { snapshot(app, "cloze-writing") }
            input.typeText(String(answer.dropFirst(2)) + "\n")
            let next = app.buttons["cloze-next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5), "round \(round)")
            sleep(1)
            if round == 0 { snapshot(app, "cloze-solved") }
            XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard went away after round \(round)")
            next.tap()
            XCTAssertTrue(app.buttons["cloze-check"].waitForExistence(timeout: 5))
        }
    }

    /// Writing practice for learners of Chinese, the word card's second step
    /// (learners of English spell inside sentences instead; RoutineTests).
    func testSpellingChecksEachAnswerAndReachesResults() {
        let app = launch(["-uiTestingChineseMode"])
        let spelling = app.buttons["today-spelling"]
        spelling.scrollIntoView(in: app, swipes: 4)
        spelling.tap()
        let input = app.textFields["spelling-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["spelling-hint"].isEnabled)
        let total = Int(app.staticTexts["spelling-position"].label.split(separator: "/").last?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0
        XCTAssertGreaterThan(total, 0)
        for round in 0..<total {
            input.tap()
            input.typeText("qqqq\n")
            XCTAssertTrue(app.staticTexts["spelling-answer"].waitForExistence(timeout: 5), "round \(round)")
            if round == 0 { snapshot(app, "spelling-answer") }
            app.buttons["spelling-next"].tap()
        }
        XCTAssertTrue(app.buttons["spelling-again"].waitForExistence(timeout: 5), app.debugDescription)
        snapshot(app, "spelling-results")
    }

    /// The three welcome scenes: learn English, the default goal, then the
    /// placement words, where one is marked known.
    private func passWelcome(_ app: XCUIApplication, snap: Bool = false) {
        let english = app.buttons["welcome-learn-english"]
        XCTAssertTrue(english.waitForExistence(timeout: 10), app.debugDescription)
        if snap { snapshot(app, "welcome-1-language") }
        english.tap()
        let goal = app.buttons["welcome-goal-30"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        if snap { snapshot(app, "welcome-2-goal") }
        goal.tap()
        let start = app.buttons["welcome-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        let word = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'welcome-word-'")).firstMatch
        XCTAssertTrue(word.exists)
        word.tap()
        XCTAssertTrue(word.isSelected)
        if snap { snapshot(app, "welcome-3-words") }
    }

    private func startFromWelcome(_ app: XCUIApplication, snap: Bool = false) {
        app.buttons["welcome-start"].tap()
    }

    func testFirstPracticeHasFiveWordsAndWelcomeIsNotRepeated() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingOnboarding", "-uiTestingLight", "-uiTestingFakePlans"]
        app.launch()
        passWelcome(app, snap: true)
        startFromWelcome(app, snap: true)
        waitForReadyCard(app)
        XCTAssertEqual(app.staticTexts["study-position"].label, "1 / 5")
        app.closeAfterSaving()
        app.launchArguments = ["-uiTestingLight", "-uiTestingFakePlans"]
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["welcome-start"].exists)
    }

    func testFinishingASetShowsTheSummaryAndWordProgress() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingOnboarding", "-uiTestingLight", "-uiTestingFakePlans", "-uiTestingChecklist"]
        app.launch()
        passWelcome(app)
        startFromWelcome(app)
        waitForReadyCard(app)
        snapshot(app, "polish-study-front")
        for _ in 0..<5 {
            waitForReadyCard(app)
            app.buttons["study-show-answer"].tap()
            let known = app.buttons["study-grade-known"]
            XCTAssertTrue(known.waitForExistence(timeout: 5))
            known.tap()
            if app.descendants(matching: .any)["study-summary"].waitForExistence(timeout: 2) { break }
        }
        XCTAssertTrue(app.descendants(matching: .any)["study-summary"].waitForExistence(timeout: 5))
        sleep(1)
        snapshot(app, "polish-session-summary")
        app.buttons["study-done"].tap()

        // After a new learner's first round, the cat suggests speaking next
        // (spelling and quizzes are steps of the words) and circles it.
        let speaking = app.buttons["today-speaking"]
        XCTAssertTrue(speaking.waitForExistence(timeout: 10))
        let suggested = NSPredicate(format: "value == '傻貓推薦'")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: suggested, object: speaking)], timeout: 5), .completed,
                       String(describing: speaking.value))
        sleep(2)
        snapshot(app, "guide-speaking-next")

        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["單字", "Words"])).firstMatch.tap()
        XCTAssertTrue(app.buttons["words-scan"].waitForExistence(timeout: 5))
        app.cells.element(boundBy: 2).tap()
        let progress = app.descendants(matching: .any)["word-progress"].firstMatch
        for _ in 0..<4 where !progress.exists { app.swipeUp() }
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        snapshot(app, "polish-word-progress")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        // WordCat Next: the weeks as squares; today's practice fills a square.
        let calendar = app.descendants(matching: .any)["me-calendar"].firstMatch
        for _ in 0..<4 where !calendar.exists { app.swipeUp() }
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        XCTAssertTrue(calendar.label.contains("學了 1 天") || calendar.label.hasPrefix("1 days"), calendar.label)
        snapshot(app, "polish-me-week")
    }

    func testLargestTextKeepsTheMainFlowUsable() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingSampleProgress", "-uiTestingFakePlans",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        let start = app.buttons["today-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        snapshot(app, "large-text-1-today")
        for _ in 0..<3 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        start.tap()
        waitForReadyCard(app)
        snapshot(app, "large-text-2-study")
        XCTAssertTrue(app.buttons["study-show-answer"].isHittable)
        app.buttons["study-show-answer"].tap()
        let known = app.buttons["study-grade-known"]
        XCTAssertTrue(known.waitForExistence(timeout: 5))
        snapshot(app, "large-text-3-answer")
        XCTAssertTrue(known.isHittable)
        XCTAssertTrue(app.buttons["study-grade-review"].isHittable)
        app.buttons["study-close"].tap()

        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        sleep(1)
        snapshot(app, "large-text-4-me")
    }

    func testLibrarySearchKeepsKeyboardAndExactMatch() {
        let app = launch()
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["單字", "Words"])).firstMatch.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("c")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        search.typeText("apture")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertEqual(search.value as? String, "capture")
        XCTAssertTrue(app.staticTexts["capture"].firstMatch.waitForExistence(timeout: 5))
        snapshot(app, "library-exact-search-keyboard")
    }

    func testSpeechVoiceAndSpeedPersist() {
        let app = launch()
        openSpeechSettings(app)
        app.buttons["speech-speed-0"].tap()
        app.buttons["speech-voice-en-US"].tap()
        let voice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'speech-pick-' ")).firstMatch
        XCTAssertTrue(voice.waitForExistence(timeout: 10), app.debugDescription)
        voice.tap()
        let selectedName = app.buttons["speech-voice-en-US"].value as? String ?? ""
        XCTAssertFalse(selectedName.isEmpty)
        snapshot(app, "speech-preferences")
        let previewEnglish = app.buttons["speech-preview-en-US"]
        previewEnglish.scrollIntoView(in: app, swipes: 3)
        previewEnglish.tap()
        let previewChinese = app.buttons["speech-preview-zh-TW"]
        previewChinese.scrollIntoView(in: app, swipes: 3)
        previewChinese.tap()
        let autoSpeak = app.switches["speech-auto-speak"]
        autoSpeak.scrollIntoView(in: app, swipes: 3)
        XCTAssertEqual(autoSpeak.value as? String, "0")
        // Tap the switch itself rather than a point in its row. A tap the
        // system drops leaves it off (iOS 27, runs 126 and 132), so retry once;
        // the retry only happens while it still reads off, so it can never
        // switch the setting back.
        let inner = autoSpeak.switches.firstMatch
        // WordCat's own switch is the whole row; the system switch inside it has no size.
        let control = inner.exists && inner.isHittable ? inner : autoSpeak
        func switchedOn(within seconds: TimeInterval) -> Bool {
            let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: autoSpeak)
            return XCTWaiter.wait(for: [on], timeout: seconds) == .completed
        }
        control.tap()
        if !switchedOn(within: 3), autoSpeak.value as? String == "0" { control.tap() }
        XCTAssertTrue(switchedOn(within: 3), app.debugDescription)
        app.closeAfterSaving()
        app.launchArguments = ["-uiTestingLight", "-uiTestingFakePlans"]
        app.launch()
        XCTAssertTrue(app.buttons["today-start"].waitForExistence(timeout: 10))
        openSpeechSettings(app)
        XCTAssertTrue(app.buttons["speech-speed-0"].isSelected)
        XCTAssertEqual(app.buttons["speech-voice-en-US"].value as? String, selectedName)
        let savedAutoSpeak = app.switches["speech-auto-speak"]
        savedAutoSpeak.scrollIntoView(in: app, swipes: 3)
        XCTAssertEqual(savedAutoSpeak.value as? String, "1")
    }

    /// WordCat Next: the plan from the first launch can be read and changed
    /// in Settings, and the level check taken again (or not).
    func testLearningPlanCanBeReadAndChanged() {
        let app = launch()
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        let settings = app.buttons["me-settings"]
        for _ in 0..<5 where !settings.isHittable { app.swipeUp() }
        settings.tap()
        let plan = app.buttons["settings-plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 5), app.debugDescription)
        plan.tap()
        XCTAssertTrue(app.descendants(matching: .any)["plan-card"].firstMatch.waitForExistence(timeout: 5))
        snapshot(app, "plan-top")
        let spelling = app.buttons["plan-focus-spelling"]
        for _ in 0..<4 where !spelling.isHittable { app.swipeUp() }
        spelling.tap()
        XCTAssertEqual(spelling.value as? String, "已選", "Picking spelling marks it")
        // More words suggests a bigger goal, applied only on a tap.
        app.buttons["plan-focus-vocabulary"].tap()
        let apply = app.buttons["plan-suggestion-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5), "picking more words suggests a bigger goal")
        snapshot(app, "plan-suggestion")
        apply.tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
        // The plan card is up at the top: back up to it, then read the goal.
        let card = app.descendants(matching: .any)["plan-card"].firstMatch
        for _ in 0..<4 where !card.exists { app.swipeDown() }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("30"), "the goal is now 30 a day: \(card.label)")
        let spellingAgain = app.buttons["plan-focus-spelling"]
        for _ in 0..<4 where !spellingAgain.isHittable { app.swipeUp() }
        let retest = app.buttons["plan-retest"]
        for _ in 0..<4 where !retest.isHittable { app.swipeUp() }
        snapshot(app, "plan-bottom")
        retest.tap()
        XCTAssertTrue(app.buttons["welcome-test-start"].waitForExistence(timeout: 5), "The level check opens on its first page")
        app.buttons["welcome-retest-cancel"].tap()
        XCTAssertTrue(retest.waitForExistence(timeout: 5), "Not now goes back to the plan")
    }

    func testSettingsAreGroupedAndReachable() {
        let app = launch()
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        let settings = app.buttons["me-settings"]
        for _ in 0..<5 where !settings.isHittable { app.swipeUp() }
        settings.tap()
        XCTAssertTrue(app.switches["settings-auto-reveal"].waitForExistence(timeout: 5))
        // Changing what is learnt rebuilds the app in the other language, and
        // Settings stays open (it used to drop back to Me).
        app.buttons["settings-study-mode-1"].tap()
        XCTAssertTrue(app.buttons["settings-study-mode-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings-study-mode-1"].isSelected, "still on Settings, now learning Chinese")
        app.buttons["settings-study-mode-0"].tap()
        XCTAssertTrue(app.switches["settings-auto-reveal"].waitForExistence(timeout: 5))
        // A swipe can carry a row right past a small screen now the choices
        // sit in the rows; drag a short way at a time until it is there.
        func reach(_ element: XCUIElement) {
            for _ in 0..<14 where !(element.exists && element.isHittable) {
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)))
            }
        }
        let reminder = app.switches["settings-reminder"]
        reach(reminder)
        XCTAssertTrue(reminder.exists, app.debugDescription)
        let intelligence = app.buttons["settings-intelligence"]
        reach(intelligence)
        XCTAssertTrue(intelligence.exists)
        snapshot(app, "settings-top")
        let speech = app.buttons["settings-speech"]
        reach(speech)
        XCTAssertTrue(speech.isHittable)
        // WordCat Next: sound effects, on until turned off.
        let sounds = app.switches["settings-sounds"]
        reach(sounds)
        XCTAssertEqual(sounds.value as? String, "1", app.debugDescription)
        app.swipeUp()
        app.swipeUp()
        snapshot(app, "settings-bottom")
        XCTAssertTrue(app.staticTexts["帳號"].exists, "back in Chinese, the account too")
        XCTAssertFalse(app.staticTexts["Account"].exists)
        for _ in 0..<6 { app.swipeDown() }
        reach(intelligence)
        intelligence.tap()
        XCTAssertTrue(app.switches["settings-ai-toggle"].waitForExistence(timeout: 5))
    }

    /// Reporting a problem is one tap from Me (top right), and from Settings.
    func testReportAProblemIsOneTapFromMe() {
        let app = launch()
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        let report = app.buttons["me-report"]
        XCTAssertTrue(report.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(report.isHittable)
        report.tap()
        let send = app.buttons["report-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(send.isEnabled, "nothing written yet")
        XCTAssertTrue(app.buttons["report-kind-0"].isSelected, "a bug by default")
        app.buttons["report-kind-2"].tap()
        XCTAssertTrue(app.buttons["report-kind-2"].isSelected)
        let text = app.descendants(matching: .any)["report-text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("The card froze on the second word")
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: send)
        // The toolbar's button can take a moment to catch up with the text on a busy simulator.
        // On iOS 18 the app used to quit here, mid-typing (see ReportProblemView's cat).
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 15), .completed,
                       "writing something lets it be sent (app state \(app.state.rawValue))")
        XCTAssertEqual(app.state, .runningForeground, "typing a report keeps the app open")
        snapshot(app, "report-problem")
        app.buttons["report-close"].tap()
        XCTAssertTrue(report.waitForExistence(timeout: 5))

        // Settings has it too.
        let settings = app.buttons["me-settings"]
        settings.scrollIntoView(in: app, swipes: 5)
        settings.tap()
        let row = app.buttons["settings-report"]
        for _ in 0..<12 where !(row.exists && row.isHittable) { app.swipeUp() }
        XCTAssertTrue(row.isHittable, app.debugDescription)
        row.tap()
        XCTAssertTrue(app.buttons["report-send"].waitForExistence(timeout: 5))
    }

    private func openSpeechSettings(_ app: XCUIApplication) {
        app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["我", "Me"])).firstMatch.tap()
        let settings = app.buttons["me-settings"]
        settings.scrollIntoView(in: app, swipes: 5)
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let speech = app.buttons["settings-speech"]
        speech.scrollIntoView(in: app, swipes: 5)
        XCTAssertTrue(speech.waitForExistence(timeout: 5))
        speech.tap()
        XCTAssertTrue(app.buttons["speech-speed-0"].waitForExistence(timeout: 10))
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != nil AND value != '' AND value != 'Loading' AND value != '載入中'"), object: app.buttons["speech-voice-en-US"])
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent(name + ".png"))
        try? app.debugDescription.write(to: directory.appendingPathComponent(name + "-hierarchy.txt"), atomically: true, encoding: .utf8)
    }
}

extension XCUIElement {
    /// Swipes up until the element can be tapped, then waits for the scroll
    /// to come to rest: a tap while the list is still gliding only stops it,
    /// so the next tap would silently miss.
    func scrollIntoView(in app: XCUIApplication, swipes: Int) {
        for _ in 0..<swipes where !isHittable { app.swipeUp() }
        guard exists else { return }
        var last = frame
        for _ in 0..<10 {
            usleep(150_000)
            let now = frame
            if now == last { return }
            last = now
        }
    }
}
