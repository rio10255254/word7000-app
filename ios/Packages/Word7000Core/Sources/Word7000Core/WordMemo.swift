import Foundation

/// The learner's own way to remember a word, a line written on its card.
/// Cleared text is kept (empty) with its time, so an older copy on another
/// phone does not bring it back.
public struct WordMemo: Codable, Equatable, Sendable {
    public static let maxLength = 80

    public var text: String
    public var updatedAt: String

    public init(text: String, updatedAt: String) {
        self.text = text
        self.updatedAt = updatedAt
    }

    /// One line, no longer than fits the card.
    public static func clean(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return String(line.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The newest of each word's; nil when nobody has any.
    static func merge(_ copies: [[String: WordMemo]?]) -> [String: WordMemo]? {
        var merged: [String: WordMemo] = [:]
        for (id, memo) in copies.compactMap({ $0 }).joined() {
            guard let known = merged[id] else { merged[id] = memo; continue }
            // The same moment twice: the same pick whichever copy comes first.
            if (memo.updatedAt, memo.text) > (known.updatedAt, known.text) { merged[id] = memo }
        }
        return merged.isEmpty ? nil : merged
    }
}

extension CustomSetState {
    public func memo(for wordId: String) -> String { notes?[wordId]?.text ?? "" }

    public func writingMemo(_ text: String, for wordId: String, now: String = DayMath.timestamp()) -> CustomSetState {
        let clean = WordMemo.clean(text)
        guard clean != memo(for: wordId) else { return self }
        var next = self
        next.notes = notes ?? [:]
        next.notes?[wordId] = WordMemo(text: clean, updatedAt: now)
        return next
    }
}
