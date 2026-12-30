import XCTest
@testable import Word7000Core

final class CatBondTests: XCTestCase {
    private func state(days: Int, words: Int = 12, from start: String = "2026-01-01") -> ProgressState {
        var analytics = LearningAnalyticsState()
        for day in 0..<days { analytics.record(date: DayMath.addDays(start, day)!, source: "a") { $0.studyKnown = words } }
        return ProgressState(analytics: analytics)
    }

    // MARK: Bond

    func testItOnlyGrows() {
        XCTAssertEqual([0, 2, 3, 13, 14, 30, 99, 100, 900].map { CatBond(days: $0).stage },
                       [.stranger, .stranger, .familiar, .familiar, .friend, .close, .close, .family, .family])
        var state = state(days: 20)
        XCTAssertEqual(CatBond.now(state: state).days, 20)
        // Months away change nothing.
        state.streak = 0
        XCTAssertEqual(CatBond.now(state: state).days, 20)
        // Speaking counts; a day with only skipped prompts does not.
        state.analytics?.record(date: "2026-08-01", source: "b") { $0.speakingCompleted = 1 }
        state.analytics?.record(date: "2026-08-02", source: "b") { $0.speakingSkipped = 4 }
        XCTAssertEqual(CatBond.now(state: state).days, 21)
        // A streak from before the daily counts is remembered.
        state.analytics?.bestStreak = 60
        XCTAssertEqual(CatBond.now(state: state).days, 60)
        XCTAssertEqual(CatBond.now(state: ProgressState()).days, 0)
    }

    func testItBringsThingsAsTheDaysAddUp() {
        func ids(_ days: Int) -> [String] { CatGoods.owned(state: ProgressState(), bond: CatBond(days: days)).map(\.id) }
        XCTAssertEqual(ids(2), [])
        XCTAssertEqual(ids(14), ["leaf", "yarn"])
        XCTAssertEqual(ids(100), ["leaf", "yarn", "grass", "photo", "bell"])
        XCTAssertEqual(CatGoods.nextGift(bond: CatBond(days: 25))?.item, CatGoods.grass)
        XCTAssertEqual(CatGoods.nextGift(bond: CatBond(days: 25))?.days, 5)
        XCTAssertNil(CatGoods.nextGift(bond: CatBond(days: 100)))
        // One id, one thing.
        XCTAssertEqual(Set(CatGoods.all.map(\.id)).count, CatGoods.all.count)
    }

    // MARK: Fish, and a shop to come

    func testADaysFishAreCapped() {
        func fish(_ change: (inout DailyLearningCounters) -> Void) -> Int {
            var day = DailyLearningCounters()
            change(&day)
            return CatPurse.earned(on: day)
        }
        XCTAssertEqual(fish { _ in }, 0)
        XCTAssertEqual(fish { $0.speakingSkipped = 9 }, 0)
        XCTAssertEqual(fish { $0.studyKnown = 1 }, 1)
        XCTAssertEqual(fish { $0.studyKnown = 20 }, 2)
        XCTAssertEqual(fish { $0.studyKnown = 500 }, 3)
        XCTAssertEqual(fish { $0.studyKnown = 20; $0.quizCorrect = 10; $0.speakingCompleted = 1 }, 5)
        XCTAssertEqual(fish { $0.studyKnown = 500; $0.quizCorrect = 500; $0.speakingCompleted = 500 }, CatPurse.dailyMost)
    }

    private let scarf = CatItem(id: "scarf", place: .collar, source: .fish(price: 30))
    private let tree = CatItem(id: "tree", place: .corner, source: .fish(price: 25))
    private let sofa = CatItem(id: "sofa", place: .corner, source: .product("cat.sofa"))

    func testBuyingSpendsWhatWasEarned() throws {
        let before = state(days: 40)
        XCTAssertEqual(CatPurse.balance(before), 40)
        let after = try XCTUnwrap(CatPurse.buying(scarf, before))
        XCTAssertEqual(CatPurse.balance(after), 10)
        XCTAssertNil(CatPurse.buying(scarf, after), "already theirs")
        XCTAssertNil(CatPurse.buying(tree, after), "too dear")
        XCTAssertNil(CatPurse.buying(CatGoods.bell, before), "a gift is not for sale")
        XCTAssertNil(CatPurse.buying(sofa, before), "nor is an App Store product, for fish")
        // On show at once, over what the cat gave.
        let goods = CatGoods.all + [scarf, tree, sofa]
        XCTAssertEqual(CatGoods.shown(state: after, bond: CatBond(days: 100), goods: goods)[.collar], scarf)
        XCTAssertEqual(CatGoods.shown(state: before, bond: CatBond(days: 100), goods: goods)[.collar], CatGoods.bell)
        XCTAssertEqual(CatGoods.shown(state: before, bond: CatBond(days: 100), products: ["cat.sofa"], goods: goods)[.corner], sofa)
    }

    func testThereIsSomethingForFishInEveryPlace() throws {
        for goods in [CatGoods.gifts, CatGoods.forFish] { XCTAssertEqual(goods.map(\.place), CatItem.Place.allCases) }
        XCTAssertFalse(CatPurse.canBuySomething(state(days: 24)))
        XCTAssertTrue(CatPurse.canBuySomething(state(days: 25)))
        // Everything there is, one at a time, and then nothing more to want.
        var rich = state(days: 250)
        for item in CatGoods.forFish { rich = try XCTUnwrap(CatPurse.buying(item, rich)) }
        XCTAssertEqual(CatPurse.balance(rich), 0)
        XCTAssertFalse(CatPurse.canBuySomething(rich))
        XCTAssertEqual(Set(CatGoods.shown(state: rich, bond: CatBond(days: 250)).values.map(\.id)), Set(CatGoods.forFish.map(\.id)))
    }

    func testPuttingThingsOut() throws {
        let bond = CatBond(days: 40)
        let start = try XCTUnwrap(CatPurse.buying(CatGoods.cactus, state(days: 40), at: "2026-03-01T00:00:00Z"))
        func sill(_ state: ProgressState) -> CatItem? { CatGoods.shown(state: state, bond: bond)[.sill] }
        XCTAssertEqual(sill(start), CatGoods.cactus)
        let leaf = try XCTUnwrap(CatGoods.placing(CatGoods.leaf, in: .sill, start, bond: bond, at: "2026-03-02T00:00:00Z"))
        XCTAssertEqual(sill(leaf), CatGoods.leaf)
        let bare = try XCTUnwrap(CatGoods.placing(nil, in: .sill, leaf, bond: bond, at: "2026-03-03T00:00:00Z"))
        XCTAssertNil(sill(bare))
        XCTAssertEqual(CatPurse.balance(bare), CatPurse.balance(start), "moving things about is free")
        XCTAssertEqual(CatGoods.shown(state: bare, bond: bond)[.rug], CatGoods.yarn, "the other places stay as they were")
        // Not what is not theirs, and nothing where it does not belong.
        XCTAssertNil(CatGoods.placing(CatGoods.photo, in: .wall, start, bond: bond))
        XCTAssertNil(CatGoods.placing(CatGoods.post, in: .corner, start, bond: bond))
        XCTAssertNil(CatGoods.placing(CatGoods.leaf, in: .wall, start, bond: bond))
        // The last change wins on every phone.
        XCTAssertNil(sill(LearningEngine.merge([bare, start, leaf])))
    }

    func testAPlaceCanBeLeftBare() {
        var state = ProgressState()
        state.cat = CatKeeping(placed: ["wall": .init(item: "", updatedAt: "2026-02-01T00:00:00Z")])
        let shown = CatGoods.shown(state: state, bond: CatBond(days: 100))
        XCTAssertNil(shown[.wall])
        XCTAssertEqual(shown[.sill], CatGoods.leaf)
    }

    func testTwoPhonesKeepEverythingAndNeverPayTwice() throws {
        let start = state(days: 40)
        let phone = try XCTUnwrap(CatPurse.buying(scarf, start, at: "2026-03-01T00:00:00Z"))
        let pad = try XCTUnwrap(CatPurse.buying(tree, start, at: "2026-03-02T00:00:00Z"))
        for merged in [LearningEngine.merge([phone, pad]), LearningEngine.merge([pad, phone])] {
            XCTAssertEqual(Set((merged.cat?.bought ?? [:]).keys), ["scarf", "tree"])
            XCTAssertEqual(CatPurse.balance(merged), 0)
        }
        XCTAssertEqual(LearningEngine.merge([phone, phone]).cat, phone.cat)
        // An older build saved over it: the phone that still has it puts it back.
        XCTAssertEqual(LearningEngine.merge([start, phone]).cat, phone.cat)
        XCTAssertNil(LearningEngine.merge([start, start]).cat)
    }

    func testStoredProgressStaysReadableBothWays() throws {
        let old = #"{"dailyTarget":20,"streak":3,"studiedToday":0,"words":{}}"#
        XCTAssertNil(try JSONDecoder().decode(ProgressState.self, from: Data(old.utf8)).cat)
        // Nothing bought, nothing written: the stored form is as before.
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(ProgressState()), as: UTF8.self).contains("\"cat\""))
        let bought = try XCTUnwrap(CatPurse.buying(scarf, state(days: 40)))
        XCTAssertEqual(try JSONDecoder().decode(ProgressState.self, from: JSONEncoder().encode(bought)), bought)
        // Learning Chinese shares the one cat.
        XCTAssertEqual(ModeProgress.view(bought, chinese: true).cat, bought.cat)
    }

    // MARK: Its day

    func testDaysDifferButOneDayIsTheSameEverywhere() {
        let dates = (0..<365).map { DayMath.addDays("2026-01-01", $0)! }
        let weather = dates.map(CatDay.weather)
        XCTAssertEqual(weather, dates.map(CatDay.weather))
        let rain = weather.filter { $0 == .rain }.count
        XCTAssertTrue((35...90).contains(rain), "\(rain)")
        for date in dates {
            for hour in 0..<24 {
                let day = CatDay.at(date: date, hour: hour)
                XCTAssertEqual(day.activity == .sleeping, day.part == .night)
                XCTAssertNotEqual(day.activity, .playing, "no toy yet")
                if day.activity == .listening { XCTAssertEqual(day.weather, .rain) }
                if day.weather == .rain { XCTAssertFalse([.watching, .sunbathing].contains(day.activity)) }
                if day.weather == .cloudy { XCTAssertNotEqual(day.activity, .sunbathing) }
            }
        }
        XCTAssertGreaterThan(Set(dates.map { CatDay.at(date: $0, hour: 14).activity }).count, 2)
        XCTAssertTrue(dates.contains { CatDay.at(date: $0, hour: 14, hasToy: true).activity == .playing })
    }

    func testItTakesAfterTheLearner() {
        let dates = (0..<300).map { DayMath.addDays("2026-01-01", $0)! }
        var quizzes = DailyLearningCounters()
        quizzes.quizCorrect = 6
        var speaking = DailyLearningCounters()
        speaking.speakingCompleted = 1
        func share(_ activity: CatActivity, _ practised: DailyLearningCounters) -> Double {
            Double(dates.filter { CatDay.at(date: $0, hour: 14, practised: practised).activity == activity }.count) / 300
        }
        XCTAssertGreaterThan(share(.reading, quizzes), 0.55)
        XCTAssertLessThan(share(.reading, DailyLearningCounters()), 0.15)
        XCTAssertGreaterThan(share(.watching, speaking), share(.watching, DailyLearningCounters()) + 0.15)
    }

    func testItWantsItsDinnerAtMealtime() {
        let waiting = CatLife(target: 20)
        XCTAssertEqual([600, 719, 720, 1019, 1020, 1439].map { waiting.appetite(minute: $0, mealtime: 720) },
                       [.content, .content, .peckish, .peckish, .hungry, .hungry])
        // An evening learner's cat does not wait till midnight.
        XCTAssertEqual([1199, 1200, 1259, 1260].map { waiting.appetite(minute: $0, mealtime: 1200) }, [.content, .peckish, .peckish, .hungry])
        XCTAssertEqual(waiting.appetite(minute: 1380, mealtime: 1380), .hungry)
        XCTAssertEqual(CatLife(bites: 1, words: 1).appetite(minute: 1200, mealtime: 720), .content)
        XCTAssertEqual(CatLife(ateCan: true).appetite(minute: 1200, mealtime: 720), .content)
        XCTAssertEqual(CatLife(condition: .weak).appetite(minute: 1200, mealtime: 720), .content)
        // At night it sleeps, hungry or not; not while it is being fed.
        XCTAssertTrue(waiting.isAsleep(hour: 3))
        XCTAssertFalse(waiting.isAsleep(hour: 23))
        XCTAssertFalse(CatLife(bites: 2, words: 2).isAsleep(hour: 3))
        XCTAssertTrue(CatLife(bites: 20, words: 20).isAsleep(hour: 23))
        XCTAssertFalse(CatLife(condition: .faint).isAsleep(hour: 3))
    }

    // MARK: The word it brings

    func testItBringsAMissedWordNotSeenToday() {
        let words = (0..<30).map { WordEntry(id: "w\($0)", word: "word\($0)", partOfSpeech: "n.", pronunciation: "", meaningZh: "字", example: "", exampleZh: "", group: "1") }
        var state = ProgressState()
        XCTAssertNil(CatWord.pick(words: words, state: state, today: "2026-05-01"))
        state.words["w1"] = WordProgress(status: .mastered, lastStudied: "2026-04-01")
        state.words["w2"] = WordProgress(status: .review, reviewCount: 9, lastStudied: "2026-05-01")
        XCTAssertNil(CatWord.pick(words: words, state: state, today: "2026-05-01"))
        for index in 10..<30 { state.words["w\(index)"] = WordProgress(status: .review, reviewCount: index, lastStudied: "2026-04-01") }
        let picks = (1...28).compactMap { CatWord.pick(words: words, state: state, today: String(format: "2026-06-%02d", $0)) }
        XCTAssertEqual(picks.count, 28)
        // The most often missed, and not the same one every day.
        XCTAssertTrue(picks.allSatisfy { Int($0.dropFirst())! >= 22 || $0 == "w2" }, "\(picks)")
        XCTAssertGreaterThan(Set(picks).count, 3)
        let days = (0..<300).filter { CatWord.comes(on: DayMath.addDays("2026-01-01", $0)!) }.count
        XCTAssertTrue((150...250).contains(days), "\(days)")
    }
}
