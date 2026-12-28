import Foundation

public enum QuizAnswerMode: String, Sendable {
    /// Show the English word, pick its Chinese meaning.
    case meaning
    /// Show the Chinese meaning, pick the English word.
    case word
}

public struct QuizOption: Equatable, Hashable, Sendable {
    public var text: String
    public var correct: Bool
}

public enum QuizBuilder {
    public static let questionCounts = [10, 20, 50]
    static let optionCount = 4
    static let distractorSample = 48

    public static func session(words: [WordEntry], count requested: Int, seed: String = SeededRandom.runtimeSeed()) -> [WordEntry] {
        let count = max(0, min(requested, words.count))
        guard count > 0 else { return [] }
        if count == words.count || Double(count) > Double(words.count) / 3 {
            return Array(SeededRandom.shuffle(words, seed: seed).prefix(count))
        }
        return SeededRandom.sampleIndexes(length: words.count, count: count, seed: "\(seed):session").map { words[$0] }
    }

    /// Questions on words the learner has met, topped up with new words only
    /// when there are too few of them. Every answer is graded, so asking about
    /// words never studied fills the review queue with guesses.
    /// `startLevel`: the chapter the level test placed the learner at; new
    /// words that top the quiz up then come from it on, as in a study session,
    /// not from chapters far too easy.
    public static func seenFirstSession(words: [WordEntry], state: ProgressState, count requested: Int,
                                        seed: String = SeededRandom.runtimeSeed(), startLevel: Int? = nil) -> [WordEntry] {
        let isSeen = { (word: WordEntry) in (state.words[word.id]?.status ?? .new) != .new }
        let seen = words.filter(isSeen)
        guard seen.count < requested else { return session(words: seen, count: requested, seed: seed) }
        let fresh = LearningEngine.skippingEasyChapters(words.filter { !isSeen($0) }, startLevel: startLevel)
        let topUp = session(words: fresh, count: requested - seen.count, seed: "\(seed):new")
        return SeededRandom.shuffle(seen + topUp, seed: "\(seed):mix")
    }

    /// Four options. Distractors are drawn from a random sample and ranked by
    /// how plausible they are next to the answer: same part of speech first,
    /// then the same level. Words that share a meaning with the answer, even
    /// one it is not quizzed by, are left out, so only one option is right.
    public static func options(vocabulary: PreparedVocabulary, wordId: String, seed: String = SeededRandom.runtimeSeed(), mode: QuizAnswerMode = .meaning, concise: Bool = false) -> [QuizOption] {
        let words = vocabulary.words
        let correctIndex = vocabulary.index(of: wordId) ?? 0
        guard words.indices.contains(correctIndex) else { return [] }
        let correctWord = words[correctIndex]
        let correctText = answerText(correctWord, mode: mode, concise: concise)
        let correctPos = primaryPartOfSpeech(correctWord.partOfSpeech)

        let candidates = SeededRandom.sampleIndexes(
            length: words.count,
            count: min(distractorSample, max(0, words.count - 1)),
            seed: "\(seed):wrong:\(wordId)",
            excluding: correctIndex
        ).enumerated().map { order, index -> (order: Int, score: Int, word: WordEntry) in
            let word = words[index]
            let score = (primaryPartOfSpeech(word.partOfSpeech) == correctPos ? 2 : 0) + (word.group == correctWord.group ? 1 : 0)
            return (order, score, word)
        }.sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }

        var used: Set<String> = [correctText]
        var wrong: [QuizOption] = []
        var nearlyRight: [WordEntry] = []
        func offer(_ word: WordEntry) {
            let text = answerText(word, mode: mode, concise: concise)
            guard !text.isEmpty, used.insert(text).inserted else { return }
            wrong.append(QuizOption(text: text, correct: false))
        }
        let senses = concise ? ExamQuestions.trimmedSenses(ExamQuestions.senses(correctWord)) : []
        for candidate in candidates where wrong.count < optionCount - 1 {
            if concise, ExamQuestions.overlaps(senses, ExamQuestions.trimmedSenses(ExamQuestions.senses(candidate.word))) {
                nearlyRight.append(candidate.word)
            } else {
                offer(candidate.word)
            }
        }
        // A bank too small to be that strict: near meanings may stand in, the
        // same one never.
        let taught = Set(ChineseDisplay.meaningParts(correctWord.meaningZh))
        for word in nearlyRight where wrong.count < optionCount - 1 {
            if taught.isDisjoint(with: ChineseDisplay.meaningParts(word.meaningZh)) { offer(word) }
        }
        return SeededRandom.shuffle([QuizOption(text: correctText, correct: true)] + wrong, seed: "\(seed):options:\(wordId)")
    }

    public static func answerText(_ word: WordEntry, mode: QuizAnswerMode, concise: Bool = false) -> String {
        mode == .word ? word.word : concise ? (ChineseDisplay.meaningParts(word.meaningZh).first ?? word.meaningZh) : word.meaningZh
    }

    /// vt, vi and v are all verbs as far as a plausible wrong answer goes.
    static func primaryPartOfSpeech(_ value: String) -> String {
        let first = value.split(whereSeparator: { $0.isWhitespace || $0 == "/" || $0 == "," || $0 == "." })
            .first.map { $0.lowercased() } ?? ""
        return first.hasPrefix("v") ? "v" : first
    }
}
