import XCTest
@testable import Word7000Core

/// The seasons and festivals at its window, its diary, and what it has
/// noticed about the learner's words.
final class CatStoryTests: XCTestCase {
    private func word(_ id: String) -> WordEntry {
        WordEntry(id: id, word: id, partOfSpeech: "n.", pronunciation: "", meaningZh: "字", example: "", exampleZh: "", group: "1")
    }

    // MARK: Seasons and festivals

    func testTheYearGoesRound() {
        XCTAssertEqual(["2026-01-15", "2026-03-01", "2026-05-31", "2026-06-01", "2026-09-01", "2026-11-30", "2026-12-01"].map(CatSeason.init(date:)),
                       [.winter, .spring, .spring, .summer, .autumn, .autumn, .winter])
    }

    func testItKeepsTheFestivals() {
        XCTAssertEqual(CatFestival.on("2026-12-31"), .newYear)
        XCTAssertEqual(CatFestival.on("2027-01-01"), .newYear)
        XCTAssertNil(CatFestival.on("2027-01-02"))
        XCTAssertEqual(CatFestival.on("2026-10-31"), .halloween)
        XCTAssertEqual(CatFestival.on("2026-12-24"), .christmas)
        XCTAssertEqual(CatFestival.on("2026-12-25"), .christmas)
        XCTAssertEqual(CatFestival.on("2026-09-25"), .midAutumn)
        // The eve to the fifth day, and 2027's on the sixth of February, which
        // the system's own calendar has a day late.
        XCTAssertEqual((3...12).map { CatFestival.on(String(format: "2027-02-%02d", $0)) != nil },
                       [false, false, true, true, true, true, true, true, false, false])
        XCTAssertEqual(CatFestival.on("2027-02-05"), .lunarNewYear)
    }

    func testItRemembersTheDayYouMet() {
        XCTAssertNil(CatFestival.on("2026-05-04", firstDay: "2026-05-04"), "not on the day itself")
        XCTAssertEqual(CatFestival.on("2027-05-04", firstDay: "2026-05-04"), .anniversary(years: 1))
        XCTAssertEqual(CatFestival.on("2029-05-04", firstDay: "2026-05-04"), .anniversary(years: 3))
        XCTAssertNil(CatFestival.on("2027-05-05", firstDay: "2026-05-04"))
        // Before any other festival that falls on it.
        XCTAssertEqual(CatFestival.on("2027-12-25", firstDay: "2026-12-25"), .anniversary(years: 1))
        XCTAssertEqual(CatFestival.on("2029-02-28", firstDay: "2028-02-29"), .anniversary(years: 1))
        XCTAssertEqual(CatFestival.on("2032-02-29", firstDay: "2028-02-29"), .anniversary(years: 4))
        XCTAssertNil(CatFestival.on("2032-02-28", firstDay: "2028-02-29"))
        XCTAssertEqual(CatDay.at(date: "2026-12-25", hour: 9).festival, .christmas)
        XCTAssertEqual(CatDay.at(date: "2026-12-25", hour: 9).season, .winter)
    }

    // MARK: The diary

    private func diary(_ days: [String: (inout DailyLearningCounters) -> Void], target: Int = 20, frozen: String? = nil) -> ProgressState {
        var analytics = LearningAnalyticsState()
        for (date, change) in days { analytics.record(date: date, source: "a", change) }
        return ProgressState(analytics: analytics, dailyTarget: target, streakFreezeDate: frozen)
    }

    private func event(_ date: String, _ state: ProgressState, today: String = "2026-04-30") -> CatDiaryPage.Event? {
        CatDiary.page(on: date, state: state, today: today)?.event
    }

    func testADayBecomesAPage() {
        let state = diary([
            "2026-04-01": { $0.studyKnown = 12 },
            "2026-04-02": { $0.studyKnown = 20 },
            "2026-04-03": { $0.studyKnown = 5 },
            "2026-04-04": { $0.studyKnown = 50; $0.speakingCompleted = 2 },
            "2026-04-05": { $0.studyKnown = 10; $0.quizCorrect = 10 },
            "2026-04-06": { $0.studyKnown = 10; $0.quizCorrect = 2; $0.quizWrong = 8 },
            "2026-04-07": { $0.studyKnown = 20; $0.speakingCompleted = 3 },
        ])
        XCTAssertNil(event("2026-03-31", state), "before the two had met")
        XCTAssertNil(event("2026-05-01", state), "not written yet")
        XCTAssertEqual(event("2026-04-01", state), .met)
        XCTAssertEqual(event("2026-04-02", state), .full)
        // The third day together: it brings the leaf, whatever else happened.
        XCTAssertEqual(event("2026-04-03", state), .gave(CatGoods.leaf))
        XCTAssertEqual(event("2026-04-04", state), .feast)
        XCTAssertEqual(event("2026-04-05", state), .perfect(10))
        XCTAssertEqual(event("2026-04-06", state), .stumbled(8))
        XCTAssertEqual(event("2026-04-07", state), .spoke(3))
        XCTAssertEqual(CatDiary.page(on: "2026-04-07", state: state, today: "2026-04-30")?.daysTogether, 7)
        XCTAssertEqual(event("2026-04-30", state), .waiting)
    }

    func testEmptyDaysHaveAPageToo() {
        let state = diary(["2026-04-01": { $0.studyKnown = 12 }, "2026-04-02": { $0.studyKnown = 3 }], frozen: "2026-04-03")
        XCTAssertEqual(event("2026-04-03", state), .tin)
        XCTAssertEqual(event("2026-04-04", state), .missed(2))
        func life(_ date: String) -> CatLife? { CatDiary.page(on: date, state: state, today: "2026-06-30")?.life }
        XCTAssertEqual(life("2026-04-02")?.condition, .well)
        XCTAssertEqual(life("2026-04-03")?.ateCan, true)
        XCTAssertEqual(life("2026-04-04")?.condition, .hungry)
        XCTAssertEqual(life("2026-04-05")?.condition, .weak)
        XCTAssertEqual(life("2026-04-10")?.condition, .faint)
        XCTAssertEqual(life("2026-05-20")?.condition, .hibernating)
        // One day without is only a missed dinner.
        let other = diary(["2026-04-01": { $0.studyKnown = 12 }])
        XCTAssertEqual(event("2026-04-02", other), .missed(1))
        XCTAssertEqual(CatDiary.page(on: "2026-04-02", state: other, today: "2026-04-30")?.life.condition, .well)
    }

    /// Only what the counts can vouch for: with a streak from before them it
    /// does not claim a day on which it gave something.
    func testItDoesNotMakeUpPresents() {
        var state = ProgressState(analytics: LearningAnalyticsState())
        for day in 1...5 { state.analytics?.record(date: "2026-04-0\(day)", source: "a") { $0.studyKnown = 20 } }
        XCTAssertEqual(event("2026-04-03", state), .gave(CatGoods.leaf))
        state.analytics?.bestStreak = 40
        XCTAssertEqual(event("2026-04-03", state), .full)
    }

    /// Turning back the pages, its room empties again: presents by the days
    /// together, what was bought by the day it was bought.
    func testItsRoomIsAsItWas() {
        var state = ProgressState(analytics: LearningAnalyticsState())
        for day in 1...30 { state.analytics?.record(date: "2026-04-\(day < 10 ? "0" : "")\(day)", source: "a") { $0.studyKnown = 20 } }
        state.cat = CatKeeping(bought: ["mouse": .init(price: 35, at: "2026-04-20T12:00:00.000Z")])
        func room(_ date: String) -> Set<String>? { CatDiary.page(on: date, state: state, today: "2026-04-30").map { Set($0.room.values.map(\.id)) } }
        XCTAssertEqual(room("2026-04-02"), [])
        XCTAssertEqual(room("2026-04-03"), ["leaf"])
        XCTAssertEqual(room("2026-04-14"), ["leaf", "yarn"], "the mouse is on the rug now, but it was still the yarn then")
        XCTAssertEqual(room("2026-04-20"), ["leaf", "mouse"])
        XCTAssertEqual(room("2026-04-30"), ["leaf", "mouse", "grass"])
        // Days together from before the counts are not taken away again.
        state.analytics?.bestStreak = 70
        XCTAssertEqual(room("2026-04-01"), ["leaf", "yarn", "grass"])
        // Put away is put away.
        state.cat?.placed = ["sill": .init(item: "", updatedAt: "2026-04-29T03:00:00.000Z")]
        XCTAssertEqual(room("2026-04-20"), ["mouse", "grass", "photo"])
        // Early in the morning in Taipei it is still yesterday in the record.
        XCTAssertEqual(DayMath.day(of: "2026-04-19T19:00:00.000Z", timeZone: TimeZone(identifier: "Asia/Taipei")!), "2026-04-20")
        XCTAssertNil(DayMath.day(of: "then"))
    }

    // MARK: The shelves

    func testEveryPlaceHasItsColumn() {
        XCTAssertEqual(CatGoods.shelves(), [CatGoods.gifts, CatGoods.forFish])
        let hat = CatItem(id: "test-hat", place: .wall, source: .product("test.hat"))
        XCTAssertEqual(CatGoods.shelves(CatGoods.all + [hat]), [CatGoods.gifts, CatGoods.forFish, [nil, nil, nil, hat, nil]])
        XCTAssertEqual(CatGoods.shelves([]), [])
        XCTAssertEqual(Set(CatGoods.all.map(\.id)).count, CatGoods.all.count, "an id is never used twice")
    }

    func testAnotherWeekCanBeLookedAt() {
        var analytics = LearningAnalyticsState()
        analytics.record(date: "2026-11-02", source: "a") { $0.studyKnown = 3 }
        let week = WeekStamps.week(of: "2026-11-05", today: "2026-11-10", analytics: analytics, coveredDay: "2026-11-03")
        XCTAssertEqual(week.map(\.mark), [.studied, .covered, .missed, .missed, .missed, .missed, .missed])
        XCTAssertEqual(week.first?.date, "2026-11-02")
        XCTAssertEqual(WeekStamps.week(of: "2026-11-10", today: "2026-11-10", analytics: analytics, coveredDay: nil).map(\.mark),
                       [.missed, .today, .ahead, .ahead, .ahead, .ahead, .ahead])
    }

    // MARK: What it has noticed

    func testItNoticesTheWords() {
        let words = (0..<12).map { word("w\($0)") }
        var state = ProgressState(streak: 28)
        XCTAssertEqual(CatFact.now(words: words, state: state, today: "2026-06-01"), [.streakNear(days: 30, left: 2)])
        state.streak = 0
        XCTAssertEqual(CatFact.now(words: words, state: state, today: "2026-06-01"), [])
        state.words["w1"] = WordProgress(status: .review, reviewCount: 2)
        XCTAssertEqual(CatFact.now(words: words, state: state, today: "2026-06-01"), [], "twice is nothing")
        state.words["w1"] = WordProgress(status: .review, reviewCount: 5)
        state.words["w2"] = WordProgress(status: .mastered, dueDate: "2026-06-02", lapses: 2, stage: 3)
        state.words["w3"] = WordProgress(status: .mastered, dueDate: "2026-06-03", stage: 3)
        var analytics = LearningAnalyticsState()
        analytics.record(date: "2026-05-31", source: "a") { $0.studyKnown = 10 }
        analytics.record(date: "2026-06-01", source: "a") { $0.studyKnown = 18 }
        state.analytics = analytics
        XCTAssertEqual(CatFact.now(words: words, state: state, today: "2026-06-01"),
                       [.slipping(word: "w1", times: 5), .stuck(word: "w2"), .moreThanYesterday(8), .tomorrow(1)])
        // Words of another bank are none of its business here.
        XCTAssertEqual(CatFact.now(words: [word("w3")], state: state, today: "2026-06-01"), [.moreThanYesterday(8)])
    }

    func testItSaysEverythingBeforeItRepeatsItself() {
        var turns = CatTurns()
        let lines = ["a", "b", "c", "d"]
        var last: String?
        for round in 0..<6 {
            var heard: Set<String> = []
            for index in 0..<4 {
                let line = turns.next(of: lines, roll: round &* 7 &+ index &* 3)
                XCTAssertNotNil(line)
                XCTAssertNotEqual(line, last)
                last = line
                if let line { heard.insert(line) }
            }
            XCTAssertEqual(heard.count, 4, "round \(round)")
        }
        XCTAssertNil(turns.next(of: [], roll: 3))
        XCTAssertEqual(turns.next(of: ["only"], roll: -5), "only")
        XCTAssertEqual(turns.next(of: ["only"], roll: .min), "only")
    }
}
