import XCTest
@testable import Word7000Core

final class CatLifeTests: XCTestCase {
    private let today = "2026-12-29"

    /// Last studied so many days ago, and so many words today.
    private func state(away: Int, words: Int = 0, speaking: Int = 0, target: Int = 20) -> ProgressState {
        var analytics = LearningAnalyticsState()
        let last = DayMath.addDays(today, -away)!
        analytics.record(date: last, source: "a") { $0.studyKnown = 12 }
        var state = ProgressState(dailyTarget: target, streak: 0, dailyProgressDate: today, lastStudyDate: last)
        if words + speaking > 0 {
            analytics.record(date: today, source: "a") { $0.studyKnown = words; $0.speakingCompleted = speaking }
            state.lastStudyDate = today
            state.studiedToday = words
            state.streak = away == 1 ? 2 : 1
        }
        state.analytics = analytics
        return state
    }

    private func condition(_ away: Int, words: Int = 0, speaking: Int = 0) -> CatLife.Condition {
        CatLife.now(state: state(away: away, words: words, speaking: speaking), today: today).condition
    }

    func testItGetsHungryByTheDayAndNeverWorseThanAsleep() {
        XCTAssertEqual([0, 1, 2, 3, 6, 7, 29, 30, 400].map { condition($0) },
                       [.well, .well, .hungry, .weak, .weak, .faint, .faint, .hibernating, .hibernating])
    }

    func testANewLearnersCatIsWell() {
        XCTAssertEqual(CatLife.now(state: ProgressState(), today: today).condition, .well)
        var first = ProgressState(streak: 1, studiedToday: 3, dailyProgressDate: today, lastStudyDate: today)
        first.analytics = LearningAnalyticsState()
        XCTAssertEqual(CatLife.now(state: first, today: today).condition, .well)
    }

    func testTenBitesPutItRight() {
        for away in [7, 30, 400] {
            XCTAssertEqual([1, 4, 5, 9, 10, 20].map { condition(away, words: $0) }, [.weak, .weak, .hungry, .hungry, .well, .well])
        }
        XCTAssertEqual(condition(3, words: 1), .weak)
        // A bite never makes it worse.
        XCTAssertEqual(condition(2, words: 1), .hungry)
        XCTAssertEqual(condition(1, words: 1), .well)
        // Speaking feeds it too.
        XCTAssertEqual(condition(9, speaking: 5), .hungry)
        // A small goal met is enough.
        XCTAssertEqual(CatLife.now(state: state(away: 9, words: 5, target: 5), today: today).condition, .well)
    }

    func testTheCanIsItsDinner() {
        var missed = state(away: 2)
        missed.streak = 6
        missed.streakFreezeDate = "2026-12-28"
        var life = CatLife.now(state: missed, today: today)
        XCTAssertEqual(life.condition, .well)
        XCTAssertTrue(life.ateCan)
        // Studying keeps it so.
        missed.lastStudyDate = today
        missed.streak = 7
        missed.studiedToday = 1
        life = CatLife.now(state: missed, today: today)
        XCTAssertEqual(life.condition, .well)
        XCTAssertTrue(life.ateCan)
        // A can eaten another week is no help now.
        var older = state(away: 2)
        older.streakFreezeDate = "2026-12-20"
        XCTAssertEqual(CatLife.now(state: older, today: today).condition, .hungry)
    }

    func testTheBowlFollowsTheGoal() {
        let half = CatLife.now(state: state(away: 1, words: 10), today: today)
        XCTAssertEqual(half.fraction, 0.5)
        XCTAssertFalse(half.isFull)
        XCTAssertTrue(CatLife.now(state: state(away: 1, words: 20), today: today).isFull)
        let stuffed = CatLife.now(state: state(away: 1, words: 40), today: today)
        XCTAssertTrue(stuffed.isStuffed)
        XCTAssertEqual(stuffed.fraction, 1)
        // Yesterday's count is not today's dinner.
        var stale = state(away: 1)
        stale.studiedToday = 20
        stale.dailyProgressDate = "2026-12-28"
        XCTAssertEqual(CatLife.now(state: stale, today: today).fraction, 0)
    }

    func testTheSettingKeepsItWell() {
        XCTAssertEqual(CatLife.now(state: state(away: 40), today: today, getsHungry: false).condition, .well)
    }

    func testItsDayGoesRoundTheClock() {
        XCTAssertEqual([0, 4, 5, 9, 10, 13, 17, 21, 22, 23].map(CatActivity.at),
                       [.sleeping, .sleeping, .stretching, .stretching, .watching, .sunbathing, .reading, .reading, .sleeping, .sleeping])
    }
}
