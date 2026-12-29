import Foundation

/// A way of practising outside today's words, as its tile stands for it.
public enum PracticeKind: String, Codable, CaseIterable, Sendable {
    case missed, spelling, quiz, meaning, mockExam, rolePlay, questions
}

/// How the last round of one kind went: written on its tile, the way a
/// teacher marks a paper. A kind that is not scored keeps only its day.
public struct PracticeMark: Codable, Equatable, Sendable {
    public var day: String
    public var right: Int?
    public var total: Int?

    public init(day: String, right: Int? = nil, total: Int? = nil) {
        self.day = day
        self.right = right
        self.total = total
    }

    /// "8/10"; nil when the round was not scored.
    public var score: String? {
        guard let right, let total, total > 0 else { return nil }
        return "\(right)/\(total)"
    }

    /// From 0 to 1; nil when the round was not scored.
    public var fraction: Double? {
        guard let right, let total, total > 0 else { return nil }
        return Double(right) / Double(total)
    }

    public var isFull: Bool { total.map { $0 > 0 && right == $0 } ?? false }
}

/// The last round of every kind of practice, and which one to do next.
public struct PracticeLog: Codable, Equatable, Sendable {
    /// By `PracticeKind.rawValue`, so a kind added later is kept by an older build.
    public private(set) var marks: [String: PracticeMark] = [:]

    public init() {}

    public subscript(kind: PracticeKind) -> PracticeMark? { marks[kind.rawValue] }

    public mutating func note(_ kind: PracticeKind, right: Int? = nil, total: Int? = nil, today: String) {
        if let total, total < 1 { return }
        marks[kind.rawValue] = PracticeMark(day: today, right: right, total: total)
    }

    public func doneToday(_ kind: PracticeKind, today: String) -> Bool { marks[kind.rawValue]?.day == today }

    /// Why a kind is the one to do now.
    public enum Reason: Equatable, Sendable {
        /// A mock exam was left halfway.
        case unfinished(answered: Int, total: Int)
        /// This many words are still shaky.
        case shaky(Int)
        /// Never tried.
        case untried
        /// The last round went badly.
        case weak(PracticeMark)
        /// Not done for this many days.
        case rested(days: Int)
        /// Everything was done today already: the one done worst, or first.
        case again
    }

    public struct Suggestion: Equatable, Sendable {
        public var kind: PracticeKind
        public var reason: Reason
    }

    /// Fewer shaky words than this are not worth a round of their own first.
    public static let enoughShaky = 5
    /// Below this the last round went badly.
    public static let weakBelow = 0.7

    /// The one thing most worth practising now: an exam left halfway, then
    /// the shaky words (once a day), then what went badly last time, what was
    /// never tried, and what has rested longest. `kinds` are those on offer,
    /// in the order the page shows them; what they already did today waits.
    public func suggestion(kinds: [PracticeKind], shaky: Int, unfinishedExam: (answered: Int, total: Int)?, today: String) -> Suggestion? {
        if let unfinishedExam, kinds.contains(.mockExam) {
            return Suggestion(kind: .mockExam, reason: .unfinished(answered: unfinishedExam.answered, total: unfinishedExam.total))
        }
        if shaky >= Self.enoughShaky, kinds.contains(.missed), !doneToday(.missed, today: today) {
            return Suggestion(kind: .missed, reason: .shaky(shaky))
        }
        // The mock exam is long and timed: never pushed, only finished.
        let open = kinds.filter { $0 != .mockExam && $0 != .missed && !doneToday($0, today: today) }
        let weak = open.compactMap { kind in self[kind].flatMap { mark in mark.fraction.map { (kind, mark, $0) } } }
            .filter { $0.2 < Self.weakBelow }
            .min { $0.2 < $1.2 }
        if let weak { return Suggestion(kind: weak.0, reason: .weak(weak.1)) }
        if let fresh = open.first(where: { self[$0] == nil }) { return Suggestion(kind: fresh, reason: .untried) }
        if let rested = open.min(by: { (self[$0]?.day ?? "") < (self[$1]?.day ?? "") }), let day = self[rested]?.day {
            let days = (DayMath.dayNumber(today) ?? 0) - (DayMath.dayNumber(day) ?? 0)
            return Suggestion(kind: rested, reason: .rested(days: max(1, days)))
        }
        if shaky > 0, kinds.contains(.missed) { return Suggestion(kind: .missed, reason: .shaky(shaky)) }
        let scored = kinds.filter { $0 != .mockExam && $0 != .missed }
        return scored.min { (self[$0]?.fraction ?? 1) < (self[$1]?.fraction ?? 1) }.map { Suggestion(kind: $0, reason: .again) }
    }
}

/// A mock exam put down halfway: a call, the app closed by the phone, or the
/// learner leaving. The paper, the answers and the time left are kept, so it
/// goes on where it stopped. The clock only runs while the paper is out.
public struct MockExamSheet: Codable, Equatable, Sendable {
    /// The bank the words came from.
    public var bank: String
    /// The options are drawn again from the same seed.
    public var seed: String
    public var wordIds: [String]
    /// What was picked, by question number.
    public var answers: [Int: String]
    public var index: Int
    public var secondsLeft: Int
    public var day: String

    /// A paper older than this is thrown away: its words have moved on.
    public static let keptDays = 7

    public init(bank: String, seed: String, wordIds: [String], answers: [Int: String], index: Int, secondsLeft: Int, day: String) {
        self.bank = bank
        self.seed = seed
        self.wordIds = wordIds
        self.answers = answers
        self.index = index
        self.secondsLeft = secondsLeft
        self.day = day
    }

    /// Worth going on with: something was answered, there is time left, the
    /// same bank is open, and it is not from long ago.
    public func canResume(bank: String, today: String) -> Bool {
        guard bank == self.bank, !answers.isEmpty, secondsLeft > 0, !wordIds.isEmpty,
              let then = DayMath.dayNumber(day), let now = DayMath.dayNumber(today) else { return false }
        return (0...Self.keptDays).contains(now - then)
    }

    /// The answers that still stand among the options drawn now; one whose
    /// wording has changed since is asked again.
    public func answers(among options: [[QuizOption]]) -> [Int: QuizOption] {
        var kept: [Int: QuizOption] = [:]
        for (number, text) in answers where options.indices.contains(number) {
            if let option = options[number].first(where: { $0.text == text }) { kept[number] = option }
        }
        return kept
    }
}
