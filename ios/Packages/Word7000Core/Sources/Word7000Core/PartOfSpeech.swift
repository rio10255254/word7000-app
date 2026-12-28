import Foundation

/// How a word's part of speech reads on its card. The built-in lists keep
/// "a" and "n / vt / vi"; a lone "a" looks like an article, and three kinds
/// of verb say no more than one.
public enum PartOfSpeech {
    private static let names: [String: String] = [
        "a": "adj.", "adj": "adj.", "ad": "adv.", "adv": "adv.", "n": "n.", "v": "v.", "vt": "vt.", "vi": "vi.",
        "prep": "prep.", "conj": "conj.", "pron": "pron.", "num": "num.", "aux": "aux.", "int": "int.", "interj": "int.",
        "abbr": "abbr.", "pl": "pl.", "phr": "phr.", "art": "art.",
        // "word" on the list says nothing.
        "word": "",
    ]

    /// "a / n" → "adj. / n."; "n / vt / vi" → "n. / v.". Anything the learner
    /// wrote in their own way is left as it is.
    public static func label(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var labels: [String] = []
        for part in trimmed.split(separator: "/") {
            var key = part.trimmingCharacters(in: .whitespaces).lowercased()
            if key.hasSuffix(".") { key.removeLast() }
            guard let name = names[key] else { return trimmed }
            if !name.isEmpty, !labels.contains(name) { labels.append(name) }
        }
        let verbs: Set<String> = ["v.", "vt.", "vi."]
        if labels.filter(verbs.contains).count > 1, let first = labels.firstIndex(where: verbs.contains) {
            labels[first] = "v."
            labels = labels.enumerated().filter { $0.offset == first || !verbs.contains($0.element) }.map(\.element)
        }
        return labels.joined(separator: " / ")
    }
}
