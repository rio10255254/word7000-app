import Foundation

/// How the cat takes an answer. It teases, but not someone who is having a
/// hard time: after a run of misses it drops the teasing until things go
/// well again, and a word that keeps slipping is never the learner's fault.
public struct CatManner: Equatable, Sendable {
    public enum Moment: Equatable, Sendable {
        case teasing
        /// A hard stretch, or the warm-up after a break.
        case gentle
        /// This word has now slipped three times or more.
        case hardWord
        /// A word that kept slipping, right at last.
        case finallyRight
    }

    public static let run = 3
    public static let hardWordMisses = 3

    /// The whole round without teasing (the first day back).
    public let alwaysGentle: Bool
    public private(set) var isGentle: Bool
    /// Right answers in a row, this one included.
    public private(set) var rightRun = 0
    private var misses = 0

    public init(alwaysGentle: Bool = false) {
        self.alwaysGentle = alwaysGentle
        isGentle = alwaysGentle
    }

    /// `wordMisses`: how often this word has slipped, this answer included;
    /// `wasSlipping`: it was waiting for review as a missed word until now.
    public mutating func note(right: Bool, wordMisses: Int, wasSlipping: Bool) -> Moment {
        if right {
            misses = 0
            rightRun += 1
            if rightRun >= Self.run, !alwaysGentle { isGentle = false }
            if wasSlipping, wordMisses >= Self.hardWordMisses { return .finallyRight }
        } else {
            rightRun = 0
            misses += 1
            if misses >= Self.run { isGentle = true }
            if wordMisses >= Self.hardWordMisses { return .hardWord }
        }
        return isGentle ? .gentle : .teasing
    }
}
