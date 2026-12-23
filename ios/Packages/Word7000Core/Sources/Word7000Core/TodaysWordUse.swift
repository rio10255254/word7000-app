import Foundation

/// WordCat Next: the last step of a speaking stage. The learner picks one of
/// the words they studied today and says a sentence of their own with it;
/// the phone checks, from the speech turned into text on the device, that
/// the word was said and that it was a sentence. Whether the sentence is
/// good English is the cat's to judge (Premium), not this check's.
public enum TodaysWordUse {
    /// Words offered to choose from.
    public static let choices = 3
    /// Fewer words than this is not yet a sentence.
    public static let minimumWords = 3

    public enum Verdict: String, Equatable, Sendable {
        /// The word, in a sentence.
        case used
        /// Another form of it (adapted for adapt): good too.
        case usedOtherForm
        /// The word was said, but too little around it to be a sentence.
        case tooShort
        /// The example on the screen, read out: practice, but not a
        /// sentence of the learner's own.
        case copied
        /// The word was not heard.
        case missing

        public var counts: Bool { self == .used || self == .usedOtherForm }
    }

    /// The words to offer: today's, the ones the learner said they knew
    /// first (in `preferred` order, the cards of today's routine), then the
    /// rest studied today; when nothing was studied today, the most recently
    /// studied. Only words that are a single English word, so a sentence can
    /// be checked for them, and first those that carry a meaning to talk
    /// about (a noun, a verb, an adjective): "into" or "could" is hard to
    /// build a sentence around, so those come up only when there is nothing else.
    public static func pick(words: [WordEntry], state: ProgressState, today: String, preferred: [String] = []) -> [String] {
        let usable = words.filter { isSingleWord($0.word) }
        let byId = Dictionary(usable.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let allStudied = usable.compactMap { word -> (id: String, last: String, known: Bool)? in
            guard let saved = state.words[word.id], saved.status != .new, let last = saved.lastStudied else { return nil }
            return (word.id, last, saved.status == .mastered)
        }
        let talkable = allStudied.filter { item in byId[item.id].map(isTalkable) ?? false }
        let todaysTalkable = talkable.filter { $0.last == today }
        let studied = talkable.isEmpty ? allStudied : talkable
        let todays = todaysTalkable.isEmpty ? allStudied.filter { $0.last == today } : todaysTalkable
        var picked: [String] = []
        func add(_ id: String) {
            if picked.count < choices, byId[id] != nil, !picked.contains(id) { picked.append(id) }
        }
        let todaysIds = Set(todays.map(\.id))
        for id in preferred where todaysIds.contains(id) && state.words[id]?.status == .mastered { add(id) }
        for item in todays.filter(\.known) { add(item.id) }
        for item in todays { add(item.id) }
        if picked.isEmpty {
            for item in studied.sorted(by: { $0.last != $1.last ? $0.last > $1.last : $0.id < $1.id }) { add(item.id) }
        }
        return picked
    }

    /// Whether a word is one to say something about: a noun, a verb or an
    /// adjective, and not one that mostly holds a sentence together.
    static func isTalkable(_ word: WordEntry) -> Bool {
        let parts = Set(word.partOfSpeech.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        guard parts.isDisjoint(with: ["pron", "prep", "conj", "aux", "num", "interj", "abbr", "word", "part"]) else { return false }
        guard !parts.isDisjoint(with: ["n", "v", "vt", "vi", "a", "adj", "pl"]) else { return false }
        return !glueWords.contains(Spelling.normalized(word.word))
    }

    /// Listed as nouns, verbs or adjectives, but only glue in a sentence.
    private static let glueWords: Set<String> = [
        "be", "do", "have", "will", "shall", "must", "may", "can", "very", "just", "such", "every", "much", "many",
        "more", "most", "own", "same", "only", "even", "well", "way", "thing", "get", "no", "yes",
    ]

    /// Whether `heard` says `word` in a sentence. `example` is the sentence
    /// shown for it: reading that out is not a sentence of one's own.
    public static func check(heard: String, word: String, example: String = "") -> Verdict {
        let target = Spelling.normalized(word)
        let said = tokens(heard)
        guard !target.isEmpty else { return .missing }
        let exact = said.contains(target)
        let otherForm = !exact && said.contains { Cloze.isOtherForm($0, of: target) }
        guard exact || otherForm else { return .missing }
        guard said.count >= minimumWords else { return .tooShort }
        guard !copies(said, tokens(example)) else { return .copied }
        return exact ? .used : .usedOtherForm
    }

    /// Whether what was said is the example read out: nearly all of it is
    /// from the example, and most of the example is there. A word or two may
    /// be misheard; changing a word of a short sentence, or adding to it,
    /// makes it the learner's own.
    private static func copies(_ said: [String], _ example: [String]) -> Bool {
        guard !said.isEmpty, !example.isEmpty else { return false }
        var left = Dictionary(example.map { ($0, 1) }, uniquingKeysWith: +)
        var shared = 0
        for word in said where (left[word] ?? 0) > 0 {
            left[word, default: 0] -= 1
            shared += 1
        }
        return Double(shared) / Double(said.count) >= 0.85 && Double(shared) / Double(example.count) >= 0.7
    }

    /// The words of what was heard, lowercased, without punctuation.
    static func tokens(_ text: String) -> [String] {
        Spelling.normalized(text)
            .split(whereSeparator: { !($0.isLetter || $0 == "'" || $0 == "-") })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'-")) }
            .filter { !$0.isEmpty }
    }

    static func isSingleWord(_ text: String) -> Bool {
        let normalized = Spelling.normalized(text)
        return !normalized.isEmpty && normalized.allSatisfy { $0.isLetter || $0 == "-" } && normalized.unicodeScalars.allSatisfy(\.isASCII)
    }
}
