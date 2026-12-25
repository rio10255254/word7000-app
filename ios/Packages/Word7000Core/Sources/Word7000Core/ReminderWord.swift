import Foundation

/// The word the daily reminder asks about on the lock screen, instead of
/// only counting how many are left.
public struct ReminderWord: Equatable, Sendable {
    /// Longer ones do not fit the card's line beside the cat.
    public static let maxLength = 14
    /// Too few learned words, and the reminder keeps its usual text.
    public static let minLearned = 5
    /// From here the card says how often it was forgotten.
    public static let mentionedMisses = 2

    public let wordId: String
    public let misses: Int

    /// Of the reviews waiting, the one forgotten most often (the longest
    /// overdue on a tie). `words` leaves out the learner's own words: they
    /// never show on a lock screen.
    ///
    /// After studying today the reminder is for tomorrow, so what comes due
    /// by then counts.
    public static func pick(words: [WordEntry], state: ProgressState, today: String, text: (WordEntry) -> String) -> ReminderWord? {
        let day = state.lastStudyDate == today ? DayMath.addDays(today, 1) ?? today : today
        var learned = 0
        var best: (word: ReminderWord, due: String)?
        for word in words {
            guard let progress = state.words[word.id], progress.status != .new else { continue }
            learned += 1
            guard let due = LearningEngine.reviewDueDate(progress), due <= day else { continue }
            let misses = min(progress.reviewCount, 999)
            if let best, misses < best.word.misses || (misses == best.word.misses && due >= best.due) { continue }
            let shown = text(word)
            guard !shown.isEmpty, shown.count <= maxLength else { continue }
            best = (ReminderWord(wordId: word.id, misses: misses), due)
        }
        return learned >= minLearned ? best?.word : nil
    }

    /// The word a tapped reminder asked about: word7000://study?word=reluctant
    public static func asked(in url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "word" }?.value.flatMap { $0.isEmpty ? nil : $0 }
    }
}
