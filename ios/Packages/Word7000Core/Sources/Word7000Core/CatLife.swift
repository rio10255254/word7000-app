import Foundation

/// How the cat is doing. Every word studied is a bite; the daily goal is a
/// full belly. Days without a word leave it hungry, then flat on the floor,
/// then at death's door (it is acting), then asleep for the winter. It never
/// dies, it never gets worse than asleep, and ten bites put it right.
///
/// Nothing of this is stored: it all follows from the last study day and what
/// was done today, so every device agrees and old progress needs no change.
public struct CatLife: Equatable, Sendable {
    public enum Condition: Int, Comparable, CaseIterable, Sendable {
        case well, hungry, weak, faint, hibernating

        public static func < (a: Condition, b: Condition) -> Bool { a.rawValue < b.rawValue }

        public var name: String {
            switch self {
            case .well: "well"
            case .hungry: "hungry"
            case .weak: "weak"
            case .faint: "faint"
            case .hibernating: "hibernating"
            }
        }
    }

    /// Bites that open its eyes, sit it up and put it right.
    public static let wakes = 1
    public static let sitsUp = 5
    public static let recovers = 10

    public var condition: Condition
    /// Everything practised today, speaking too.
    public var bites: Int
    /// Today's words, toward the goal.
    public var words: Int
    public var target: Int
    /// Yesterday was missed, and it helped itself to the Cat Can.
    public var ateCan: Bool

    public init(condition: Condition = .well, bites: Int = 0, words: Int = 0, target: Int = 20, ateCan: Bool = false) {
        self.condition = condition
        self.bites = bites
        self.words = words
        self.target = max(1, target)
        self.ateCan = ateCan
    }

    /// How full the bowl is.
    public var fraction: Double { min(1, Double(max(0, words)) / Double(target)) }
    public var isFull: Bool { words >= target }
    /// Twice the goal: it can hardly sit up.
    public var isStuffed: Bool { words >= target * 2 }
    /// Too weak to walk about.
    public var isDown: Bool { condition >= .weak }

    /// `getsHungry` off (a setting): always well, whatever was missed.
    public static func now(state: ProgressState, today: String, getsHungry: Bool = true) -> CatLife {
        let words = state.dailyProgressDate == today ? max(0, state.studiedToday) : 0
        let bites = max(words, state.analytics?.day(today).practiceActions ?? 0)
        var life = CatLife(bites: bites, words: words, target: state.dailyTarget)
        guard getsHungry, let now = DayMath.dayNumber(today), let last = lastFed(before: today, state: state).flatMap(DayMath.dayNumber) else { return life }
        let days = now - last
        if days == 2, let covered = state.streakFreezeDate.flatMap(DayMath.dayNumber), covered == now - 1 {
            life.ateCan = true
            return life
        }
        let hunger: Condition = switch days {
        case ...1: .well
        case 2: .hungry
        case 3..<7: .weak
        case 7..<30: .faint
        default: .hibernating
        }
        life.condition = after(bites: bites, full: life.isFull, from: hunger)
        return life
    }

    static func after(bites: Int, full: Bool, from hunger: Condition) -> Condition {
        if full || bites >= recovers { return .well }
        if bites >= sitsUp { return min(hunger, .hungry) }
        if bites >= wakes { return min(hunger, .weak) }
        return hunger
    }

    /// The last day before today with any practice; nil for a new learner,
    /// whose cat has never been let down.
    private static func lastFed(before today: String, state: ProgressState) -> String? {
        if let last = state.lastStudyDate, last < today { return last }
        // Studied today already: the day before that is in the daily counts.
        if state.streak > 1 {
            return state.streakFreezeDate == DayMath.addDays(today, -1) ? DayMath.addDays(today, -2) : DayMath.addDays(today, -1)
        }
        guard let analytics = state.analytics else { return nil }
        return analytics.days.keys.filter { $0 < today }.sorted(by: >).first { analytics.day($0).practiceActions > 0 }
    }
}

/// What the cat does with its day once it has eaten.
public enum CatActivity: String, CaseIterable, Sendable {
    case stretching, watching, sunbathing, reading, sleeping

    public static func at(hour: Int) -> CatActivity {
        switch hour {
        case 5..<10: .stretching
        case 10..<13: .watching
        case 13..<17: .sunbathing
        case 17..<22: .reading
        default: .sleeping
        }
    }
}
