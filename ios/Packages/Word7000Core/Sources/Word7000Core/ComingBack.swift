import Foundation

/// The first day back after a break. The streak is gone by then and most
/// reviews have run late, so the day opens with a few cards that are likely
/// still remembered instead of the oldest ones.
public enum ComingBack {
    /// Days since the last study day: two missed in between, one more than
    /// streak protection can cover.
    public static let daysAway = 3
    public static let warmUpSize = 5
    /// From here the welcome says it has been a long time.
    public static let longBreak = 14

    public struct Welcome: Equatable, Sendable {
        /// Days since the last study day.
        public let days: Int
        /// Words of this bank ever studied.
        public let learned: Int
        /// The cards to warm up with.
        public let warmUpIds: [String]

        public var isLongBreak: Bool { days >= ComingBack.longBreak }
    }

    /// Nil on any other day: studied lately, already studied today, or too
    /// few words known for a warm-up.
    public static func welcome(words: [WordEntry], state: ProgressState, today: String) -> Welcome? {
        guard let last = state.lastStudyDate.flatMap(DayMath.dayNumber), let now = DayMath.dayNumber(today),
              now - last >= daysAway else { return nil }
        let warmUp = warmUpIds(words: words, state: state, today: today)
        guard warmUp.count == warmUpSize else { return nil }
        let learned = words.lazy.filter { (state.words[$0.id]?.status ?? .new) != .new }.count
        return Welcome(days: now - last, learned: learned, warmUpIds: warmUp)
    }

    /// Whether today's words are the first after such a break: the streak has
    /// just begun again, and nothing else was studied in the days before.
    /// Never a learner's very first day.
    public static func isFirstDay(state: ProgressState, today: String) -> Bool {
        guard state.streak == 1, state.lastStudyDate == today, let now = DayMath.dayNumber(today) else { return false }
        let before = state.words.values.lazy.compactMap(\.lastStudied).filter { $0 < today }.max()
        return before.flatMap(DayMath.dayNumber).map { now - $0 >= daysAway } ?? false
    }

    /// The words least likely to have been forgotten: those that have used
    /// up the smallest part of their wait (longer waits first on a tie).
    static func warmUpIds(words: [WordEntry], state: ProgressState, today: String) -> [String] {
        var picks: [(id: String, waited: Int, interval: Int, order: Int)] = []
        for (order, word) in words.enumerated() {
            guard let progress = state.words[word.id], progress.status == .mastered else { continue }
            let stage = LearningEngine.reviewStage(progress)
            guard stage >= 1, let waited = LearningEngine.daysWaited(progress, today: today) else { continue }
            picks.append((word.id, waited, LearningEngine.reviewIntervalDays[stage], order))
        }
        picks.sort { a, b in
            let left = a.waited * b.interval, right = b.waited * a.interval
            if left != right { return left < right }
            return a.interval != b.interval ? a.interval > b.interval : a.order < b.order
        }
        return picks.prefix(warmUpSize).map(\.id)
    }
}
