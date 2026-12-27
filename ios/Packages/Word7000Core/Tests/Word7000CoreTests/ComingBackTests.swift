import XCTest
@testable import Word7000Core

final class ComingBackTests: XCTestCase {
    private func word(_ id: String) -> WordEntry {
        WordEntry(id: id, word: id, partOfSpeech: "n.", pronunciation: "", meaningZh: "", example: "", exampleZh: "", group: "Core 1")
    }

    private func known(_ stage: Int, last: String) -> WordProgress {
        WordProgress(status: .mastered, dueDate: DayMath.addDays(last, LearningEngine.reviewIntervalDays[stage]), lastStudied: last, stage: stage)
    }

    private let ids = ["a", "b", "c", "d", "e", "f", "g"]

    func testTheWelcomeNeedsABreakLongerThanStreakProtection() {
        let words = ids.map(word)
        let saved = Dictionary(uniqueKeysWithValues: ids.map { ($0, known(3, last: "2026-12-01")) })
        let state = ProgressState(lastStudyDate: "2026-12-01", words: saved)
        XCTAssertNil(ComingBack.welcome(words: words, state: state, today: "2026-12-01"))
        XCTAssertNil(ComingBack.welcome(words: words, state: state, today: "2026-12-03"), "one missed day is covered")
        let back = ComingBack.welcome(words: words, state: state, today: "2026-12-04")
        XCTAssertEqual(back?.days, 3)
        XCTAssertEqual(back?.learned, 7)
        XCTAssertEqual(back?.isLongBreak, false)
        XCTAssertEqual(ComingBack.welcome(words: words, state: state, today: "2026-12-15")?.isLongBreak, true)
        // One card today and the day goes on as usual.
        let studied = LearningEngine.markKnown(state, wordId: "a", today: "2026-12-04")
        XCTAssertNil(ComingBack.welcome(words: words, state: studied, today: "2026-12-04"))
        // Never studied, or a clock behind the last study day.
        XCTAssertNil(ComingBack.welcome(words: words, state: ProgressState(), today: "2026-12-04"))
        XCTAssertNil(ComingBack.welcome(words: words, state: state, today: "2026-11-20"))
    }

    func testAWarmUpNeedsFiveWordsOnceKnown() {
        var saved = Dictionary(uniqueKeysWithValues: ["a", "b", "c", "d"].map { ($0, known(3, last: "2026-12-01")) })
        saved["e"] = WordProgress(status: .review, reviewCount: 1, dueDate: "2026-12-01", lastStudied: "2026-12-01", stage: 0)
        var state = ProgressState(lastStudyDate: "2026-12-01", words: saved)
        XCTAssertNil(ComingBack.welcome(words: ids.map(word), state: state, today: "2026-12-10"))
        state.words["f"] = known(1, last: "2026-12-01")
        let back = ComingBack.welcome(words: ids.map(word), state: state, today: "2026-12-10")
        XCTAssertEqual(back?.warmUpIds, ["a", "b", "c", "d", "f"])
        XCTAssertEqual(back?.learned, 6, "a missed word was studied too")
        // Words of another bank are not counted or shown.
        XCTAssertNil(ComingBack.welcome(words: [word("a")], state: state, today: "2026-12-10"))
    }

    func testTheWarmUpTakesTheWordsLeastLikelyForgotten() {
        let state = ProgressState(lastStudyDate: "2026-12-01", words: [
            "a": known(1, last: "2026-12-01"),   // 10 of 1 day
            "b": known(3, last: "2026-12-01"),   // 10 of 7
            "c": known(6, last: "2026-12-01"),   // 10 of 60
            "d": known(5, last: "2026-11-11"),   // 30 of 30
            "e": known(4, last: "2026-11-27"),   // 14 of 14: a tie, shorter wait
            "f": known(7, last: "2026-11-01"),   // 40 of 120
            // Saved without the day it was studied: counted back from its due date.
            "g": WordProgress(status: .mastered, dueDate: "2027-01-30", stage: 6),  // 10 of 60, later in the list
        ])
        XCTAssertEqual(ComingBack.warmUpIds(words: ids.map(word), state: state, today: "2026-12-11"), ["c", "g", "f", "d", "e"])
    }

    func testTheFirstDayBackLastsAllDay() {
        let saved = Dictionary(uniqueKeysWithValues: ids.map { ($0, known(3, last: "2026-12-01")) })
        var state = ProgressState(streak: 6, lastStudyDate: "2026-12-01", words: saved)
        XCTAssertFalse(ComingBack.isFirstDay(state: state, today: "2026-12-05"), "nothing studied yet: that is the welcome")
        state = LearningEngine.normalizeForDate(state, today: "2026-12-05")
        for id in ["a", "b"] { state = LearningEngine.markKnown(state, wordId: id, today: "2026-12-05") }
        XCTAssertEqual(state.streak, 1)
        XCTAssertTrue(ComingBack.isFirstDay(state: state, today: "2026-12-05"))
        state = LearningEngine.markKnown(LearningEngine.normalizeForDate(state, today: "2026-12-06"), wordId: "c", today: "2026-12-06")
        XCTAssertFalse(ComingBack.isFirstDay(state: state, today: "2026-12-06"))
        // The very first day has nothing before it.
        let new = LearningEngine.markKnown(ProgressState(), wordId: "a", today: "2026-12-05")
        XCTAssertFalse(ComingBack.isFirstDay(state: new, today: "2026-12-05"))
    }

    func testAWarmUpIsRememberedWithTheSession() throws {
        let session = StudySession(cardIds: ["a", "b"], sourceKey: "k", warmUp: true)
        XCTAssertEqual(session.grading("a", as: .review).warmUp, true)
        let decoded = try JSONDecoder().decode(StudySession.self, from: JSONEncoder().encode(session))
        XCTAssertEqual(decoded.warmUp, true)
        // Sessions saved by earlier versions have no such field.
        let plain = try JSONEncoder().encode(StudySession(cardIds: ["a"], sourceKey: "k"))
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("warmUp"))
        XCTAssertNil(try JSONDecoder().decode(StudySession.self, from: plain).warmUp)
    }

    // MARK: The cat's manner

    func testTheCatStopsTeasingAfterThreeMissesAndStartsAgainAfterThreeRights() {
        var manner = CatManner()
        func answer(_ right: Bool) -> CatManner.Moment { manner.note(right: right, wordMisses: right ? 0 : 1, wasSlipping: false) }
        XCTAssertEqual([answer(false), answer(false), answer(true)], [.teasing, .teasing, .teasing], "a right answer ends the run")
        XCTAssertEqual([answer(false), answer(false), answer(false)], [.teasing, .teasing, .gentle])
        XCTAssertEqual([answer(true), answer(false), answer(true), answer(true)], [.gentle, .gentle, .gentle, .gentle])
        XCTAssertEqual(answer(true), .teasing)
    }

    func testAHardWordIsNeverTheLearnersFault() {
        var manner = CatManner()
        XCTAssertEqual(manner.note(right: false, wordMisses: 2, wasSlipping: true), .teasing)
        XCTAssertEqual(manner.note(right: false, wordMisses: 3, wasSlipping: true), .hardWord)
        XCTAssertEqual(manner.note(right: true, wordMisses: 3, wasSlipping: true), .finallyRight)
        XCTAssertEqual(manner.note(right: true, wordMisses: 3, wasSlipping: false), .teasing, "only the first time it comes right")
    }

    func testTheFirstDayBackIsGentleThroughout() {
        var manner = CatManner(alwaysGentle: true)
        for _ in 0..<5 { XCTAssertEqual(manner.note(right: true, wordMisses: 0, wasSlipping: false), .gentle) }
    }
}
