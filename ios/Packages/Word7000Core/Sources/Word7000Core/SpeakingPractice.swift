import Foundation

/// Reviewed questions have their own answers; ordinary word examples are a
/// separate practice activity and are never presented as answers to a question.
public enum SpeakingPractice {
    public enum Activity: String, Codable, CaseIterable, Identifiable, Sendable {
        case questions, examples
        public var id: String { rawValue }
    }

    public struct Entry: Decodable, Sendable {
        public let id: String
        public let word: String
        public let keywordZh: String
        public let question: String
        /// The question in Traditional Chinese, for learners of Chinese.
        public let questionZh: String?
        public let answerEn: String
        public let answerZh: String
    }

    private struct Document: Decodable {
        let schemaVersion: Int
        let records: [Entry]
    }

    public static let entries: [Entry] = {
        guard let url = Bundle.module.url(forResource: "speaking-prompts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let document = try? JSONDecoder().decode(Document.self, from: data), document.schemaVersion == 1 else { return [] }
        return document.records
    }()

    private static let byWord = Dictionary(entries.map { ($0.word.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })

    /// Conversation questions for the Taiwan Mandarin bank (learners of
    /// Chinese), by word id: speaking-zh.json.
    struct TaiwanQuestion: Decodable {
        let id: String
        let word: String
        let questionZh: String
        let questionEn: String
        let answerZh: String
        let answerEn: String
    }

    private struct TaiwanDocument: Decodable {
        let schemaVersion: Int
        let records: [TaiwanQuestion]
    }

    static let taiwanQuestions: [String: TaiwanQuestion] = {
        guard let url = Bundle.module.url(forResource: "speaking-zh", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let document = try? JSONDecoder().decode(TaiwanDocument.self, from: data), document.schemaVersion == 1 else { return [:] }
        return Dictionary(document.records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }()

    /// How many recently practised words are remembered, so the next
    /// sessions ask about other words first.
    public static let recentLimit = 300

    /// Words for one session, preferring ones not practised recently. When
    /// too few are left, the words practised longest ago fill the session.
    /// `recent` runs from the oldest to the latest practised word id.
    public static func session(from candidates: [WordEntry], recent: [String], count: Int, seed: String = SeededRandom.runtimeSeed()) -> [WordEntry] {
        let order = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: { _, latest in latest })
        let fresh = candidates.filter { order[$0.id] == nil }
        guard fresh.count < count else { return QuizBuilder.session(words: fresh, count: count, seed: seed) }
        let oldestFirst = candidates.compactMap { word in order[word.id].map { (word, $0) } }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
        return SeededRandom.shuffle(fresh + oldestFirst.prefix(max(0, count - fresh.count)), seed: seed)
    }

    /// One speaking practice mixing both kinds of prompt: about three in five
    /// are reviewed conversation questions (for words that have one), the rest
    /// build on a word's example sentence, which every word has. A question
    /// comes first, then they alternate. Each word appears once.
    public static func mixedSession(from candidates: [WordEntry], recent: [String], count: Int,
                                    seed: String = SeededRandom.runtimeSeed()) -> [(word: WordEntry, activity: Activity)] {
        let size = max(0, count)
        let withQuestions = candidates.filter { entry(for: $0) != nil }
        let questionCount = min(withQuestions.count, (size * 3 + 4) / 5)
        let questions = session(from: withQuestions, recent: recent, count: questionCount, seed: "\(seed):questions")
        let taken = Set(questions.map(\.id))
        let examples = session(from: candidates.filter { !taken.contains($0.id) }, recent: recent,
                               count: size - questions.count, seed: "\(seed):examples")
        var result: [(word: WordEntry, activity: Activity)] = []
        var nextQuestion = questions[...], nextExample = examples[...]
        while !nextQuestion.isEmpty || !nextExample.isEmpty {
            if let word = nextQuestion.popFirst() { result.append((word, .questions)) }
            if let word = nextExample.popFirst() { result.append((word, .examples)) }
        }
        return result
    }

    /// Open questions: a question to answer in one's own words for each
    /// word that has one, with example sentences only to make up the count
    /// when too few words have a question (a small scanned bank).
    ///
    /// Words in `familiar` (already studied) are asked about first: a question
    /// about a word never met is a vocabulary test, not speaking practice.
    /// The rest come from the words nearest `chapter`, where the learner is.
    public static func openSession(from candidates: [WordEntry], recent: [String], count: Int,
                                   familiar: Set<String> = [], chapter: Int? = nil,
                                   seed: String = SeededRandom.runtimeSeed()) -> [(word: WordEntry, activity: Activity)] {
        let size = max(0, count)
        let asked = candidates.filter { entry(for: $0) != nil }
        let done = Set(recent)
        let known = QuizBuilder.session(words: asked.filter { familiar.contains($0.id) && !done.contains($0.id) },
                                        count: size, seed: "\(seed):familiar")
        let chosen = Set(known.map(\.id))
        var others = asked.filter { !chosen.contains($0.id) }
        if let chapter {
            let fresh = others.filter { !done.contains($0.id) }.enumerated()
                .sorted { (distance($0.element, from: chapter), $0.offset) < (distance($1.element, from: chapter), $1.offset) }
                .prefix(nearbyPool).map(\.element)
            if fresh.count >= size - known.count { others = fresh }
        }
        let questions = known + session(from: others, recent: recent, count: size - known.count, seed: "\(seed):questions")
        guard questions.count < size else { return questions.map { ($0, .questions) } }
        let taken = Set(questions.map(\.id))
        let examples = session(from: candidates.filter { !taken.contains($0.id) }, recent: recent,
                               count: size - questions.count, seed: "\(seed):examples")
        return questions.map { ($0, .questions) } + examples.map { ($0, .examples) }
    }

    /// How many of the nearest words a session is drawn from, so two in a row differ.
    static let nearbyPool = 60

    /// Chapters between the word's group ("Core 3") and `chapter`; a word of no chapter counts as far.
    private static func distance(_ word: WordEntry, from chapter: Int) -> Int {
        guard let own = word.group.split(separator: " ").last.flatMap({ Int($0) }) else { return 100 }
        return abs(own - chapter)
    }

    /// How the sample answer begins, to start one's own from: "I had to
    /// adapt…". Nil when it is too short to give only its beginning.
    public static func opener(of answer: String, chinese: Bool) -> String? {
        let first = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if chinese {
            // Up to the first comma, or the subject and what follows it.
            guard let stop = first.firstIndex(where: { "，。！？；、".contains($0) }) else { return nil }
            let clause = first[..<stop]
            return first[stop] == "，" && (2...10).contains(clause.count) ? clause + "，…" : nil
        }
        // After a word that asks for more ("I would start with…"), never in the
        // middle of a phrase ("I do one tiny…"), and leaving three words to find.
        let words = first.prefix { !".!?".contains($0) }.split(separator: " ")
        guard words.count >= 6, let end = (3...min(6, words.count - 3)).last(where: {
            leadsOn.contains(words[$0 - 1].lowercased().trimmingCharacters(in: .punctuationCharacters))
        }) else { return nil }
        return words.prefix(end).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;:")) + "…"
    }

    private static let leadsOn: Set<String> = [
        "a", "an", "the", "to", "of", "in", "on", "at", "for", "with", "from", "by", "about", "into", "as", "than", "like",
        "that", "when", "if", "because", "so", "and", "or", "but", "while", "after", "before",
        "is", "are", "was", "were", "be", "am", "would", "could", "should", "can", "will", "might", "must", "may",
        "usually", "often", "always", "sometimes", "never", "only", "more", "most", "such",
        "my", "your", "his", "her", "our", "their", "its",
    ]

    /// `recent` with `wordId` moved to the end, keeping the latest `recentLimit`.
    public static func remembering(_ wordId: String, in recent: [String]) -> [String] {
        var next = recent.filter { $0 != wordId }
        next.append(wordId)
        return Array(next.suffix(recentLimit))
    }

    public static func candidates(from words: [WordEntry], activity: Activity) -> [WordEntry] {
        activity == .examples ? words : words.filter { entry(for: $0) != nil }
    }

    public static func entry(for word: WordEntry) -> Entry? {
        // A Taiwan Mandarin word has its own question, about the Chinese.
        if let taiwan = taiwanQuestions[word.id], taiwan.word == word.meaningZh {
            return Entry(id: word.id + "-tw", word: word.word, keywordZh: taiwan.word, question: taiwan.questionEn,
                         questionZh: taiwan.questionZh, answerEn: taiwan.answerEn, answerZh: taiwan.answerZh)
        }
        guard let entry = byWord[word.word.lowercased()] else { return nil }
        if entry.id.hasPrefix(word.id + "-") { return entry }
        let senses = ChineseDisplay.meaningParts(word.meaningZh)
        return senses.contains(entry.keywordZh) ? entry : nil
    }

    public static func card(for word: WordEntry, mode: ConversationPromptMode) -> ConversationPromptCard? {
        guard let entry = entry(for: word) else { return nil }
        let chinese = mode == .chinese
        return ConversationPromptCard(
            keyword: chinese ? entry.keywordZh : entry.word,
            keywordPronunciation: chinese ? ChineseDisplay.pronunciationWithTones(entry.keywordZh) : "",
            question: chinese ? (entry.questionZh ?? entry.question) : entry.question,
            questionSupport: chinese ? "Answer in Chinese and try to use \u{201C}\(entry.keywordZh)\u{201D}." : "試著用 \(entry.word) 回答兩到三句，說出自己的經驗或想法。",
            referenceAnswer: chinese ? entry.answerZh : entry.answerEn,
            referenceTranslation: chinese ? entry.answerEn : entry.answerZh,
            // The question in the learner's own language, shown when they tap it.
            questionGloss: chinese ? (entry.questionZh != nil ? entry.question : nil) : entry.questionZh
        )
    }

    public static func exampleExercise(for word: WordEntry, mode: ConversationPromptMode) -> ConversationPromptCard {
        let chinese = mode == .chinese
        let keyword = chinese ? ChineseDisplay.conciseMeaning(word.meaningZh) : word.word
        let example = chinese ? word.exampleZh : word.example
        return ConversationPromptCard(
            keyword: keyword,
            keywordPronunciation: chinese ? ChineseDisplay.pronunciationWithTones(keyword) : "",
            question: chinese
                ? (example.isEmpty ? "說說看，你在什麼情況下會用到「\(keyword)」。" : "幫這個例句多加一個細節：接下來可能發生什麼事？")
                : (example.isEmpty
                    ? "Describe a situation in which you could use \u{201C}\(keyword)\u{201D}."
                    : "Add a detail to this example. What could happen next?"),
            questionSupport: chinese ? "Try two sentences in Chinese, using the word above." : "以這個字或例句為起點，多說一個人物、地點或原因。",
            referenceAnswer: example,
            referenceTranslation: chinese ? word.example : word.exampleZh,
            questionGloss: chinese
                ? (example.isEmpty ? "Describe a situation in which you could use \u{201C}\(keyword)\u{201D}." : "Add a detail to this example. What could happen next?")
                : (example.isEmpty ? "說說看，你在什麼情況下會用到 \(keyword)。" : "幫這個例句多加一個細節：接下來可能發生什麼事？")
        )
    }
}
