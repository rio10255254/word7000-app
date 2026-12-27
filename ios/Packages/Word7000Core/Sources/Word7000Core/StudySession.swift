import Foundation

public enum StudyGrade: String, Codable, Sendable {
    case known, review
}

/// One run through a stack of cards.
public struct StudySession: Codable, Equatable, Sendable {
    /// A missed card comes back once, a few cards later, while the answer is
    /// still fresh enough to be worth a second look but not so soon that it
    /// is just recalled from the screen a moment ago. Only once: more than
    /// that made a session feel like the same few words over and over, and a
    /// missed word is due again anyway.
    public static let requeueGap = 4
    static let maxRequeuesPerCard = 1

    /// At most one card in four comes back for a second look: with every
    /// missed card repeated, a hard session ran half as long again with the
    /// same words. The rest of the missed words are due again next time anyway.
    public static func maxRequeues(initialCount: Int) -> Int {
        max(1, (initialCount + 3) / 4)
    }

    /// Card ids in the order they will be shown, including re-queued misses.
    public private(set) var cardIds: [String]
    public private(set) var index: Int
    /// Distinct words in the session as it was built, for the summary.
    public let initialCount: Int
    public private(set) var knownIds: [String]
    public private(set) var reviewIds: [String]
    /// What the session was built from; a different key means rebuild.
    public let sourceKey: String
    public private(set) var requeued: [String: Int]
    /// The few easy cards on the first day back (`ComingBack`). Optional, so
    /// sessions saved before it still load.
    public let warmUp: Bool?

    public init(cardIds: [String], sourceKey: String, warmUp: Bool? = nil) {
        var seen = Set<String>()
        let unique = cardIds.filter { seen.insert($0).inserted }
        self.cardIds = unique
        self.index = 0
        self.initialCount = unique.count
        self.knownIds = []
        self.reviewIds = []
        self.sourceKey = sourceKey
        self.requeued = [:]
        self.warmUp = warmUp
    }

    public var currentCardId: String? { cardIds.indices.contains(index) ? cardIds[index] : nil }
    public var upcomingCardId: String? { cardIds.indices.contains(index + 1) ? cardIds[index + 1] : nil }
    public var isComplete: Bool { index >= cardIds.count }
    public var done: Int { min(index, cardIds.count) }
    public var total: Int { cardIds.count }

    /// Grades the card on screen. A grade for any other card is ignored.
    public func grading(_ cardId: String, as grade: StudyGrade) -> StudySession {
        guard currentCardId == cardId else { return self }
        var next = self
        let timesRequeued = requeued[cardId] ?? 0
        let insertAt = min(cardIds.count, index + 1 + Self.requeueGap)
        // Near the end there may be no card left to put between them; showing
        // the same card again straight away is not a second look, so skip it.
        let requeuedSoFar = requeued.values.reduce(0, +)
        if grade == .review, timesRequeued < Self.maxRequeuesPerCard, insertAt > index + 1,
           requeuedSoFar < Self.maxRequeues(initialCount: initialCount) {
            next.cardIds.insert(cardId, at: insertAt)
            next.requeued[cardId] = timesRequeued + 1
        }
        // The summary reports each word once, by the last answer given for it.
        next.knownIds.removeAll { $0 == cardId }
        next.reviewIds.removeAll { $0 == cardId }
        if grade == .known { next.knownIds.append(cardId) } else { next.reviewIds.append(cardId) }
        next.index += 1
        return next
    }
}
