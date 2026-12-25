import Foundation

/// A round to listen to on the way somewhere: today's words, the missed ones,
/// then those due in the next days.
public enum ListeningSet {
    public static let limit = 20
    public static let daysAhead = 3

    public static func pick(words: [WordEntry], state: ProgressState, today: String) -> [String] {
        let ahead = DayMath.addDays(today, daysAhead) ?? today
        var studied: [String] = [], missed: [(id: String, misses: Int)] = [], soon: [(id: String, due: String)] = []
        for word in words {
            guard let progress = state.words[word.id], progress.status != .new else { continue }
            if progress.lastStudied == today {
                studied.append(word.id)
            } else if progress.status == .review {
                missed.append((word.id, progress.reviewCount))
            } else if let due = LearningEngine.reviewDueDate(progress), due <= ahead {
                soon.append((word.id, due))
            }
        }
        // `sorted` keeps no promise about equals; the word list's order decides them.
        let misses = missed.enumerated().sorted { ($1.element.misses, $0.offset) < ($0.element.misses, $1.offset) }.map(\.element.id)
        let dues = soon.enumerated().sorted { ($0.element.due, $0.offset) < ($1.element.due, $1.offset) }.map(\.element.id)
        return Array((studied + misses + dues).prefix(limit))
    }
}

extension LearningEngine {
    /// "Not sure of this one", said while only listening: the word joins the
    /// missed ones, but hearing it is not studying, so today's count, the
    /// streak and the day it was last studied stay as they are.
    public static func flagUnsure(_ state: ProgressState, wordId: String, today: String, changedAt: String = DayMath.timestamp()) -> ProgressState {
        guard let progress = state.words[wordId], progress.status == .mastered else { return state }
        var next = state
        var word = progress
        word.status = .review
        word.difficult = true
        word.dueDate = today
        word.lapses = (progress.lapses ?? 0) + 1
        word.reviewCount += 1
        word.stage = 0
        word.statusUpdatedAt = changedAt
        next.words[wordId] = word
        return next
    }

    /// Takes that back. Stamped now, so a copy already synced gives way.
    public static func unflag(_ state: ProgressState, wordId: String, to saved: WordProgress, changedAt: String = DayMath.timestamp()) -> ProgressState {
        var next = state
        var word = saved
        word.favorite = state.progress(for: wordId).favorite
        word.favoritedAt = state.progress(for: wordId).favoritedAt
        word.favoriteUpdatedAt = state.progress(for: wordId).favoriteUpdatedAt
        word.statusUpdatedAt = changedAt
        next.words[wordId] = word
        return next
    }
}
