import Foundation

/// What the cat does with its day once it has eaten.
public enum CatActivity: String, CaseIterable, Sendable {
    case stretching, watching, sunbathing, reading, sleeping
    /// Indoors, with rain on the window.
    case listening
    /// With its ball of yarn or its mouse, once it has one.
    case playing
}

/// One moment of the cat's day: the weather at its window and what it is up
/// to. No two days are quite alike, and it takes after the learner: a day of
/// speaking has it chatting to the birds, a day of quizzes finds it with a
/// book. All of it follows from the date, the hour and what was practised, so
/// every device tells the same story and nothing is stored.
public struct CatDay: Equatable, Sendable {
    public enum Part: String, CaseIterable, Sendable {
        case morning, noon, afternoon, evening, night

        public init(hour: Int) {
            self = switch hour {
            case 5..<10: .morning
            case 10..<13: .noon
            case 13..<17: .afternoon
            case 17..<22: .evening
            default: .night
            }
        }
    }

    public enum Weather: String, CaseIterable, Sendable {
        case sunny, cloudy, rain
    }

    public var part: Part
    public var weather: Weather
    public var season: CatSeason
    /// What is being celebrated, if anything.
    public var festival: CatFestival?
    public var activity: CatActivity

    public init(part: Part, weather: Weather = .sunny, season: CatSeason = .summer, festival: CatFestival? = nil, activity: CatActivity) {
        self.part = part
        self.weather = weather
        self.season = season
        self.festival = festival
        self.activity = activity
    }

    /// Quiz answers that make a day one of quizzes.
    static let quizDay = 5

    public static func at(date: String, hour: Int, practised: DailyLearningCounters = DailyLearningCounters(),
                          hasToy: Bool = false, firstDay: String? = nil) -> CatDay {
        let part = Part(hour: hour)
        let weather = weather(on: date)
        return CatDay(part: part, weather: weather, season: CatSeason(date: date), festival: CatFestival.on(date, firstDay: firstDay),
                      activity: activity(part, weather: weather, practised: practised, hasToy: hasToy,
                                         roll: roll("\(date)|\(part.rawValue)")))
    }

    /// About two days in three are sunny, one in six rains.
    public static func weather(on date: String) -> Weather {
        switch roll(date + "|weather") % 12 {
        case ..<8: .sunny
        case ..<10: .cloudy
        default: .rain
        }
    }

    private static func activity(_ part: Part, weather: Weather, practised: DailyLearningCounters, hasToy: Bool,
                                 roll: Int) -> CatActivity {
        if part == .night { return .sleeping }
        // Two times in three it does as the learner did.
        var mine: [CatActivity] = []
        if practised.speakingCompleted > 0, weather != .rain, part != .evening { mine.append(.watching) }
        if practised.quizCorrect + practised.quizWrong >= quizDay { mine.append(.reading) }
        if !mine.isEmpty, roll % 3 != 0 { return mine[roll / 3 % mine.count] }
        var pool: [CatActivity]
        switch part {
        case .morning: pool = [.stretching, .stretching, .watching]
        case .noon: pool = [.watching, .watching, .sunbathing]
        case .afternoon: pool = [.sunbathing, .sunbathing, .watching]
        case .evening, .night: pool = [.reading, .reading]
        }
        // No birds and no sun in the rain, and no sun to lie in under cloud.
        if weather == .rain { pool = part == .evening ? [.listening, .reading] : [.listening, .listening, .reading] }
        if weather == .cloudy { pool = pool.map { $0 == .sunbathing ? .watching : $0 } }
        if hasToy { pool.append(.playing) }
        return pool[roll / 3 % pool.count]
    }

    private static func roll(_ seed: String) -> Int {
        Int(SeededRandom.scramble(SeededRandom.hash(seed)) >> 4)
    }
}

/// How much the cat would like its dinner, on a day it has not been let down.
/// Mealtime is when the learner asked to be reminded: their hour is its hour.
public enum CatAppetite: Int, Comparable, Sendable {
    case content, peckish, hungry

    /// How long after mealtime a glance at the bowl becomes a paw on it, and
    /// the hour by which it always does.
    static let patience = 300
    static let latest = 21 * 60

    public static func < (a: CatAppetite, b: CatAppetite) -> Bool { a.rawValue < b.rawValue }
}

extension CatLife {
    /// Minutes are of the day, 0 to 1439.
    public func appetite(minute: Int, mealtime: Int) -> CatAppetite {
        guard condition == .well, !isFull, bites == 0, !ateCan, minute >= mealtime else { return .content }
        return minute < min(mealtime + CatAppetite.patience, CatAppetite.latest) ? .peckish : .hungry
    }

    /// In the small hours it sleeps, fed or not, unless someone is feeding it.
    public func isAsleep(hour: Int) -> Bool {
        condition == .well && (isFull ? CatDay.Part(hour: hour) == .night : bites == 0 && hour < 5)
    }
}

/// The word it brings: one the learner has missed before and has not seen
/// today, the ones that slip most often first.
public enum CatWord {
    static let among = 8

    public static func pick(words: [WordEntry], state: ProgressState, today: String) -> String? {
        var missed: [(id: String, misses: Int, order: Int)] = []
        for (order, word) in words.enumerated() {
            guard let progress = state.words[word.id], progress.status == .review, progress.lastStudied != today else { continue }
            missed.append((word.id, progress.reviewCount + (progress.lapses ?? 0), order))
        }
        missed.sort { ($1.misses, $0.order) < ($0.misses, $1.order) }
        let top = missed.prefix(among)
        guard !top.isEmpty else { return nil }
        return top[Int(SeededRandom.scramble(SeededRandom.hash(today + "|word"))) % top.count].id
    }

    /// Not every day: two in three.
    public static func comes(on date: String) -> Bool {
        SeededRandom.scramble(SeededRandom.hash(date + "|brings")) % 3 != 0
    }
}
