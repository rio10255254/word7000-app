import Foundation

/// A page of the cat's diary: one day as it was for the cat. Nothing is
/// written down as the days go by; any page, years back, is worked out from
/// the daily counts when it is opened.
public struct CatDiaryPage: Equatable, Sendable {
    /// What made the day, the most telling thing first.
    public enum Event: Equatable, Sendable {
        /// The first day of all.
        case met
        /// It brought something that day.
        case gave(CatItem)
        case festival(CatFestival)
        /// Twice the goal or more.
        case feast
        /// A quiz with nothing wrong, and one with a good deal wrong.
        case perfect(Int)
        case stumbled(Int)
        case spoke(Int)
        case full
        /// A few bites, short of the goal.
        case nibble
        /// Missed: it opened the can, or so many days with an empty bowl.
        case tin
        case missed(Int)
        /// Today, and nothing yet.
        case waiting
    }

    public var date: String
    public var event: Event
    public var practised: DailyLearningCounters
    public var day: CatDay
    /// What stood in its room, and what it wore.
    public var room: [CatItem.Place: CatItem]
    /// Days together up to and including this one.
    public var daysTogether: Int
    public var target: Int

    public var bites: Int { practised.practiceActions }

    /// How it was at the end of that day.
    public var life: CatLife {
        var life = CatLife(bites: bites, words: practised.goalActions, target: target)
        switch event {
        case .tin: life.ateCan = true
        // One day without: it has only missed its dinner.
        case .missed(let days) where days > 1: life.condition = days == 2 ? .hungry : days < 7 ? .weak : days < 30 ? .faint : .hibernating
        default: break
        }
        return life
    }
}

public enum CatDiary {
    /// The first day with any practice.
    public static func firstDay(_ analytics: LearningAnalyticsState?) -> String? {
        analytics?.days.filter { $0.value.values.contains { $0.practiceActions > 0 } }.keys.min()
    }

    /// The page for `date`; nil before the first day and after today.
    public static func page(on date: String, state: ProgressState, today: String, products: Set<String> = []) -> CatDiaryPage? {
        guard date <= today, let analytics = state.analytics, let first = firstDay(analytics), date >= first,
              let number = DayMath.dayNumber(date) else { return nil }
        let practised = analytics.day(date)
        var fed: [String] = []
        for (day, sources) in analytics.days where day <= date && sources.values.contains(where: { $0.practiceActions > 0 }) { fed.append(day) }
        let room = Self.room(on: date, days: fed.count, state: state, products: products)
        let day = CatDay.at(date: date, hour: 14, practised: practised, hasToy: room[.rug].map { CatGoods.toys.contains($0.id) } ?? false,
                            firstDay: first)
        let event: CatDiaryPage.Event
        if practised.practiceActions > 0 {
            event = happened(practised, on: date, first: first, count: fed.count, festival: day.festival, state: state)
        } else if date == today {
            event = .waiting
        } else if date == state.streakFreezeDate {
            event = .tin
        } else {
            let last = fed.max().flatMap(DayMath.dayNumber) ?? number
            event = .missed(max(1, number - last))
        }
        return CatDiaryPage(date: date, event: event, practised: practised, day: day, room: room, daysTogether: fed.count, target: max(1, state.dailyTarget))
    }

    /// Of what stands there now, only what it had by then; and where that had
    /// not come yet, whatever did before it.
    private static func room(on date: String, days: Int, state: ProgressState, products: Set<String>) -> [CatItem.Place: CatItem] {
        let bond = CatBond.now(state: state)
        // Days from before the daily counts come on top.
        let then = CatBond(days: days + bond.days - CatBond.counted(state.analytics))
        let had = CatGoods.owned(state: state, bond: then, products: products).filter { item in
            guard case .fish = item.source, let bought = state.cat?.bought?[item.id] else { return true }
            return (DayMath.day(of: bought.at) ?? String(bought.at.prefix(10))) <= date
        }
        return CatGoods.shown(state: state, bond: bond, products: products).compactMapValues { item in
            had.contains(item) ? item : had.last { $0.place == item.place }
        }
    }

    private static func happened(_ day: DailyLearningCounters, on date: String, first: String, count: Int, festival: CatFestival?,
                                 state: ProgressState) -> CatDiaryPage.Event {
        if date == first { return .met }
        // Only when every day is accounted for: streaks from before the daily
        // counts brought their presents sooner.
        if CatBond.now(state: state).days == CatBond.counted(state.analytics),
           let gift = CatGoods.gifts.first(where: { $0.source == .gift(days: count) }) { return .gave(gift) }
        if let festival { return .festival(festival) }
        let target = max(1, state.dailyTarget), answers = day.quizCorrect + day.quizWrong
        if day.goalActions >= target * 2 { return .feast }
        if answers >= CatDay.quizDay, day.quizWrong == 0 { return .perfect(answers) }
        if answers >= CatDay.quizDay, day.quizWrong * 2 > answers { return .stumbled(day.quizWrong) }
        if day.speakingCompleted > 0 { return .spoke(day.speakingCompleted) }
        return day.goalActions >= target ? .full : .nibble
    }
}
