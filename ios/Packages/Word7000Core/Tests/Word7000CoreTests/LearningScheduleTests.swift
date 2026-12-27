import XCTest
@testable import Word7000Core

final class LearningScheduleTests: XCTestCase {
    // MARK: Last study day after today

    func testALastStudyDayAfterTodayIsNotAMissedDay() {
        // Synced from a device a time zone ahead, or after flying west.
        let synced = ProgressState(streak: 30, dailyProgressDate: "2026-10-27", lastStudyDate: "2026-10-27")
        let opened = LearningEngine.normalizeForDate(synced, today: "2026-10-26")
        XCTAssertEqual(opened.streak, 30)
        XCTAssertNil(opened.streakFreezeDate)

        let studied = LearningEngine.markKnown(opened, wordId: "a", today: "2026-10-26", changedAt: "2026-10-26T08:00:00.000Z")
        XCTAssertEqual(studied.streak, 30)
        XCTAssertEqual(studied.lastStudyDate, "2026-10-27", "the last study day never moves back")
        XCTAssertEqual(studied.studiedToday, 1)

        // The next day continues from the later date as usual.
        let nextDay = LearningEngine.markKnown(studied, wordId: "b", today: "2026-10-28", changedAt: "2026-10-28T08:00:00.000Z")
        XCTAssertEqual(nextDay.streak, 31)
        XCTAssertEqual(nextDay.lastStudyDate, "2026-10-28")
    }

    func testMergingWithADeviceAheadKeepsTheStreak() {
        let here = ProgressState(streak: 12, dailyProgressDate: "2026-10-26", lastStudyDate: "2026-10-26")
        let ahead = ProgressState(streak: 13, dailyProgressDate: "2026-10-27", lastStudyDate: "2026-10-27")
        let merged = LearningEngine.normalizeForDate(LearningEngine.merge([here, ahead]), today: "2026-10-26")
        XCTAssertEqual(merged.streak, 13)
        // The streak is safe until the end of the 28th, so tonight needs no reminder.
        let plan = StreakReminderPlan.make(progress: merged, now: date("2026-10-26T23:30:00Z"), enabled: true, calendar: utcCalendar)
        XCTAssertFalse(plan.activeNow)
    }

    func testWidgetCountsALaterStudyDayAsStudied() {
        let snapshot = HomeWidgetSnapshot(date: "2026-10-26", studiedToday: 3, dailyTarget: 20, streak: 9, lastStudyDate: "2026-10-27",
                                          streakFreezeDate: nil, chineseInterface: false, words: [:])
        let display = snapshot.display(on: "2026-10-26")
        XCTAssertEqual(display.streak, 9)
        XCTAssertTrue(display.studiedToday)
    }

    // MARK: Studying ahead of schedule

    func testAWordRecalledBeforeItIsDueKeepsItsBox() {
        var state = LearningEngine.markKnown(.empty, wordId: "a", today: "2026-10-01", changedAt: "2026-10-01T08:00:00.000Z")
        XCTAssertEqual(state.words["a"]?.stage, 3)
        XCTAssertEqual(state.words["a"]?.dueDate, "2026-10-08")

        // Seen again on each of the next days, long before it is due.
        for day in ["2026-10-02", "2026-10-03", "2026-10-04", "2026-10-05"] {
            state = LearningEngine.markKnown(state, wordId: "a", today: day, changedAt: "\(day)T08:00:00.000Z")
            XCTAssertEqual(state.words["a"]?.stage, 3, day)
        }
        XCTAssertEqual(state.words["a"]?.dueDate, "2026-10-12", "the wait restarts from the last recall")

        // Once due, a recall confirms it.
        state = LearningEngine.markKnown(state, wordId: "a", today: "2026-10-12", changedAt: "2026-10-12T08:00:00.000Z")
        XCTAssertEqual(state.words["a"]?.stage, 6)
        XCTAssertEqual(state.words["a"]?.dueDate, "2026-12-11")
    }

    // MARK: Words known on first sight

    func testAWordEverMissedClimbsBoxByBox() {
        var state = LearningEngine.markReview(.empty, wordId: "a", today: "2026-10-01")
        for (day, stage) in [("2026-10-01", 1), ("2026-10-02", 2), ("2026-10-05", 3), ("2026-10-12", 4), ("2026-10-26", 5)] {
            state = LearningEngine.markKnown(state, wordId: "a", today: day)
            XCTAssertEqual(state.words["a"]?.stage, stage, day)
        }
        // Known on sight, forgotten a week later: from the bottom, box by box.
        var slipped = LearningEngine.markKnown(.empty, wordId: "b", today: "2026-10-01")
        slipped = LearningEngine.markReview(slipped, wordId: "b", today: "2026-10-08")
        for (day, stage) in [("2026-10-08", 1), ("2026-10-09", 2), ("2026-10-12", 3), ("2026-10-19", 4)] {
            slipped = LearningEngine.markKnown(slipped, wordId: "b", today: day)
            XCTAssertEqual(slipped.words["b"]?.stage, stage, day)
        }
    }

    func testOnlyARecallConfirmsAWordNotAQuizAnswer() {
        let state = LearningEngine.markKnown(.empty, wordId: "a", today: "2026-10-01")
        XCTAssertEqual(LearningEngine.markQuizCorrect(state, wordId: "a", today: "2026-10-08").words["a"]?.stage, 4)
        // Saved before scheduling existed: marked known, never missed.
        let old = ProgressState(words: ["a": WordProgress(status: .mastered, lastStudied: "2026-09-01")])
        XCTAssertEqual(LearningEngine.markKnown(old, wordId: "a", today: "2026-10-08").words["a"]?.stage, 6)
    }

    func testAConfirmedWordForgottenStartsOver() {
        var state = LearningEngine.markKnown(.empty, wordId: "a", today: "2026-10-01")
        state = LearningEngine.markKnown(state, wordId: "a", today: "2026-10-08")
        state = LearningEngine.markReview(state, wordId: "a", today: "2026-12-07")
        XCTAssertEqual(state.words["a"]?.stage, 0)
        XCTAssertEqual(state.words["a"]?.lapses, 1)
        state = LearningEngine.markKnown(state, wordId: "a", today: "2026-12-07")
        XCTAssertEqual(state.words["a"]?.dueDate, "2026-12-08")
    }

    func testReviewSamplesNameTheBoxAndNeverTheWord() {
        func sample(_ progress: WordProgress, _ today: String = "2026-10-08") -> String? {
            LearningEngine.reviewSample(progress, today: today)
        }
        let known = WordProgress(status: .mastered, dueDate: "2026-10-08", lastStudied: "2026-10-01", stage: 3)
        XCTAssertEqual(sample(known), "k3")
        XCTAssertEqual(sample(known, "2026-10-12"), "k3")
        XCTAssertEqual(sample(known, "2026-10-13"), "k3.late")
        XCTAssertNil(sample(known, "2026-10-07"), "not due")
        XCTAssertNil(LearningEngine.reviewSample(nil, today: "2026-10-08"))
        let learned = WordProgress(status: .mastered, reviewCount: 1, dueDate: "2026-10-08", lastStudied: "2026-10-07", stage: 1)
        XCTAssertEqual(sample(learned), "b1")
        XCTAssertEqual(sample(learned, "2026-10-09"), "b1")
        XCTAssertEqual(sample(learned, "2026-10-10"), "b1.late")
        XCTAssertNil(sample(WordProgress(status: .review, dueDate: "2026-10-08", stage: 0)))
    }

    func testAnOverdueWordStillMovesOnAndAQuizAnswerAheadDoesNot() {
        let base = ProgressState(words: ["a": WordProgress(status: .mastered, dueDate: "2026-10-05", lastStudied: "2026-09-28", stage: 3)])
        let late = LearningEngine.markQuizCorrect(base, wordId: "a", today: "2026-10-09", changedAt: "2026-10-09T08:00:00.000Z")
        XCTAssertEqual(late.words["a"]?.stage, 4)
        let early = LearningEngine.markQuizCorrect(base, wordId: "a", today: "2026-10-01", changedAt: "2026-10-01T08:00:00.000Z")
        XCTAssertEqual(early.words["a"]?.stage, 3)
        XCTAssertEqual(early.words["a"]?.dueDate, "2026-10-08")
    }

    func testASmallBankStudiedDailyDoesNotJumpToLongWaits() {
        let words = (0..<5).map { word("w\($0)") }
        var state = ProgressState.empty
        for offset in 0..<5 {
            let day = DayMath.addDays("2026-10-01", offset)!
            for entry in LearningEngine.buildStudyQueue(words: words, state: state, today: day, limit: 20, seed: "s\(offset)") {
                state = LearningEngine.markKnown(state, wordId: entry.id, today: day, changedAt: "\(day)T08:00:00.000Z")
            }
        }
        for entry in words {
            XCTAssertEqual(state.words[entry.id]?.stage, 3, entry.id)
            XCTAssertEqual(state.words[entry.id]?.dueDate, "2026-10-12", entry.id)
        }
    }

    func testWordsStudiedTodayWaitUntilAfterTheNewOnes() {
        let words = (0..<10).map { word("w\($0)") }
        var state = ProgressState.empty
        state = LearningEngine.markReview(state, wordId: "w0", today: "2026-10-20", changedAt: "2026-10-20T08:00:00.000Z")
        state = LearningEngine.markReview(state, wordId: "w1", today: "2026-10-28", changedAt: "2026-10-28T08:00:00.000Z")
        let queue = LearningEngine.buildStudyQueue(words: words, state: state, today: "2026-10-28", limit: 4, seed: "q").map(\.id)
        XCTAssertTrue(queue.contains("w0"))
        XCTAssertFalse(queue.contains("w1"))
        let counts = LearningEngine.studyQueueCounts(words: words, state: state, today: "2026-10-28", limit: 4)
        XCTAssertEqual([counts.fresh, counts.review, counts.total], [3, 1, 4])
        // When nothing else is left they still come.
        let onlyThem = LearningEngine.buildStudyQueue(words: Array(words.prefix(2)), state: state, today: "2026-10-28", limit: 4, seed: "q")
        XCTAssertEqual(Set(onlyThem.map(\.id)), ["w0", "w1"])
    }

    func testAMissedCardComesBackOnceAndNeverStraightAway() {
        var session = StudySession(cardIds: ["a", "b", "c"], sourceKey: "k")
        session = session.grading("a", as: .review)
        session = session.grading("b", as: .known)
        session = session.grading("c", as: .known)
        session = session.grading("a", as: .review)
        XCTAssertTrue(session.isComplete)
        XCTAssertEqual(session.cardIds, ["a", "b", "c", "a"])

        var last = StudySession(cardIds: ["a", "b"], sourceKey: "k")
        last = last.grading("a", as: .known)
        last = last.grading("b", as: .review)
        XCTAssertTrue(last.isComplete)
        XCTAssertEqual(last.reviewIds, ["b"])
    }

    func testReviewsLeaveRoomForNewWordsAndRetriesAreCapped() {
        XCTAssertEqual(LearningEngine.newWordSlots(size: 10, due: 20, fresh: 10), 4)
        XCTAssertEqual(LearningEngine.newWordSlots(size: 15, due: 20, fresh: 10), 6)
        XCTAssertEqual(LearningEngine.newWordSlots(size: 10, due: 2, fresh: 10), 8)
        XCTAssertEqual(LearningEngine.newWordSlots(size: 10, due: 20, fresh: 1), 1)
        // Ability in half-levels: a level or two above it is drawn most.
        XCTAssertEqual(LearningEngine.newWordLevelWeight(level: 8, ability: 12), 10)
        XCTAssertEqual(LearningEngine.newWordLevelWeight(level: 6, ability: 12), 6)
        XCTAssertEqual(LearningEngine.newWordLevelWeight(level: 1, ability: 12), 1)
        XCTAssertEqual(LearningEngine.newWordLevelWeight(level: 14, ability: 12), 1)
        XCTAssertEqual(LearningEngine.newWordLevelWeight(level: nil, ability: 12), 6)
        XCTAssertEqual(LearningEngine.estimateAbility([]), 8)
        XCTAssertEqual(LearningEngine.estimateAbility([(1, 5, 5), (14, 0, 0)]), 8)
        let middling = (1...14).map { (level: $0, seen: 10, knew: $0 <= 6 ? 10 : $0 <= 8 ? 5 : 0) }
        XCTAssertEqual(LearningEngine.estimateAbility(middling), 15)
        XCTAssertEqual(LearningEngine.favouredLevels(ability: 12), 7...8)
        XCTAssertEqual(LearningEngine.favouredLevels(ability: 15), 8...9)
        XCTAssertEqual(LearningEngine.favouredLevels(ability: 28), 14...14)
        var custom = word("b")
        custom.group = "Custom"
        let listed = [word("a"), custom]
        let met = LearningEngine.markKnown(.empty, wordId: "a", today: "2026-10-01", changedAt: "2026-10-01T08:00:00.000Z")
        XCTAssertEqual(LearningEngine.abilityEstimate(words: listed, state: met).seen, 1)
        XCTAssertEqual(LearningEngine.coreLevel("Core 12"), 12)
        XCTAssertNil(LearningEngine.coreLevel("Custom"))

        var session = StudySession(cardIds: ["a", "b", "c", "d", "e", "f", "g", "h"], sourceKey: "k")
        while let id = session.currentCardId { session = session.grading(id, as: .review) }
        XCTAssertEqual(session.cardIds.count, 10)
    }

    // MARK: Merging the daily count

    func testMergingTheSameDayCountsEveryWordStudiedOnEitherDevice() {
        var phone = ProgressState.empty
        for index in 0..<10 {
            phone = LearningEngine.markKnown(phone, wordId: "p\(index)", today: "2026-10-26", changedAt: "2026-10-26T08:00:00.000Z")
        }
        var pad = ProgressState.empty
        for index in 0..<5 {
            pad = LearningEngine.markKnown(pad, wordId: "t\(index)", today: "2026-10-26", changedAt: "2026-10-26T09:00:00.000Z")
        }
        XCTAssertEqual(LearningEngine.merge([phone, pad]).studiedToday, 15)
        XCTAssertEqual(LearningEngine.merge([pad, phone]).studiedToday, 15)
        // The same words on both devices still count once.
        XCTAssertEqual(LearningEngine.merge([phone, phone]).studiedToday, 10)
        // Words studied on an earlier day do not count towards today.
        var older = ProgressState.empty
        older = LearningEngine.markKnown(older, wordId: "o", today: "2026-10-25", changedAt: "2026-10-25T08:00:00.000Z")
        XCTAssertEqual(LearningEngine.merge([phone, older]).studiedToday, 10)
    }

    // MARK: Quiz and spelling word choice

    func testQuizAsksSeenWordsAndTopsUpWithNewOnes() {
        let words = (0..<200).map { word("w\($0)") }
        var state = ProgressState.empty
        let seenIds = ["w3", "w50", "w77", "w101", "w120", "w150", "w160", "w170", "w199"]
        for id in seenIds {
            state = LearningEngine.markKnown(state, wordId: id, today: "2026-10-01", changedAt: "2026-10-01T08:00:00.000Z")
        }
        for run in 0..<20 {
            let session = QuizBuilder.seenFirstSession(words: words, state: state, count: 10, seed: "run-\(run)")
            XCTAssertEqual(session.count, 10)
            XCTAssertEqual(Set(session.map(\.id)).count, 10)
            XCTAssertTrue(Set(seenIds).isSubset(of: Set(session.map(\.id))), "every seen word is asked")
        }
        // Seen words shuffle in with the new ones rather than always leading.
        let firsts = Set((0..<20).map { QuizBuilder.seenFirstSession(words: words, state: state, count: 10, seed: "run-\($0)")[0].id })
        XCTAssertGreaterThan(firsts.count, 1)
    }

    func testQuizTopsUpFromTheChapterTheLevelTestPlacedTheLearnerAt() {
        let words = (1...6).flatMap { level in
            (0..<20).map { WordEntry(id: "L\(level)-\($0)", word: "word", partOfSpeech: "n", pronunciation: "", meaningZh: "字",
                                     example: "", exampleZh: "", group: "Core \(level)") }
        }
        let session = QuizBuilder.seenFirstSession(words: words, state: .empty, count: 10, seed: "placed", startLevel: 4)
        XCTAssertEqual(session.count, 10)
        XCTAssertTrue(session.allSatisfy { (LearningEngine.coreLevel($0.group) ?? 0) >= 4 }, "no words from chapters too easy")
    }

    func testQuizWithEnoughSeenWordsAsksOnlySeenWords() {
        let words = (0..<200).map { word("w\($0)") }
        var state = ProgressState.empty
        for index in stride(from: 0, to: 200, by: 10) {
            state = LearningEngine.markReview(state, wordId: "w\(index)", today: "2026-10-01", changedAt: "2026-10-01T08:00:00.000Z")
        }
        let session = QuizBuilder.seenFirstSession(words: words, state: state, count: 10, seed: "only-seen")
        XCTAssertEqual(session.count, 10)
        XCTAssertTrue(session.allSatisfy { state.words[$0.id] != nil })
        // Fewer words than asked: everything there is.
        XCTAssertEqual(QuizBuilder.seenFirstSession(words: Array(words.prefix(4)), state: state, count: 10, seed: "tiny").count, 4)
        XCTAssertEqual(QuizBuilder.seenFirstSession(words: [], state: state, count: 10, seed: "none").count, 0)
    }

    // MARK: Helpers

    private func word(_ id: String) -> WordEntry {
        WordEntry(id: id, word: id, partOfSpeech: "n", pronunciation: "", meaningZh: id, example: "", exampleZh: "", group: "Core 1")
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
}
