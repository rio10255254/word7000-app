import XCTest
@testable import Word7000Core

final class PracticeQualityTests: XCTestCase {
    func testScannedDifferentSenseDoesNotBorrowAnUnrelatedExample() {
        var source = word("bright", "bright", "明亮的")
        source.example = "The room was bright in the morning."
        source.exampleZh = "這個房間早上很明亮。"
        let rows = [ReviewedScanWord(meaningZh: "聰明的", partOfSpeech: "a", word: "bright")]
        let scanned = WordBanks.buildScannedWords(rows, coreWords: [source], requireMatchingExample: true)
        XCTAssertEqual(scanned.first?.meaningZh, "聰明的")
        XCTAssertEqual(scanned.first?.example, "")
        XCTAssertEqual(scanned.first?.exampleZh, "")
        let matching = WordBanks.buildScannedWords([.init(meaningZh: "明亮的", partOfSpeech: "a", word: "bright")], coreWords: [source], requireMatchingExample: true)
        XCTAssertEqual(matching.first?.example, source.example)
    }

    func testScannedExamplesAllowFormattingDifferencesButNotDifferentWordClasses() {
        var source = word("own", "record", "紀錄；記載")
        source.partOfSpeech = "n"
        source.example = "This record shows every delivery."
        source.exampleZh = "這份紀錄列出了每次配送。"
        let matching = WordBanks.buildScannedWords([.init(meaningZh: "記載, 紀錄", partOfSpeech: "noun", word: "RECORD")],
                                                  coreWords: [source], requireMatchingExample: true)
        XCTAssertEqual(matching.first?.example, source.example)
        let different = WordBanks.buildScannedWords([.init(meaningZh: "紀錄；記載", partOfSpeech: "v", word: "record")],
                                                   coreWords: [source], requireMatchingExample: true)
        XCTAssertTrue(different.first?.example.isEmpty == true)
    }

    func testExactSearchComesFirstWhenBrowsingAlphabetically() {
        let words = [word("1", "catalog", "目錄"), word("2", "cat", "貓"), word("3", "aardvark", "cat")]
        let found = PreparedVocabulary(words).filter(state: .empty, query: "cat", filter: .all,
                                                     options: .init(sort: .alphabetical), rankedSearch: true)
        XCTAssertEqual(found.map(\.word), ["cat", "catalog", "aardvark"])
    }

    func testSeveralLevelsCanBeChosenAtOnce() {
        func inLevel(_ id: String, _ level: Int) -> WordEntry {
            WordEntry(id: id, word: "w\(id)", partOfSpeech: "n", pronunciation: "", meaningZh: "字",
                      example: "", exampleZh: "", group: "Core \(level)")
        }
        let vocabulary = PreparedVocabulary([inLevel("1", 1), inLevel("2", 3), inLevel("3", 5), inLevel("4", 7)])
        let some = vocabulary.filter(state: .empty, query: "", filter: .all, options: .init(level: "Core 3,Core 7"))
        XCTAssertEqual(some.map(\.id), ["2", "4"])
        XCTAssertEqual(vocabulary.filter(state: .empty, query: "", filter: .all, options: .init(level: "Core 5")).map(\.id), ["3"])
        XCTAssertEqual(vocabulary.filter(state: .empty, query: "", filter: .all, options: .init(level: "all")).count, 4)
        XCTAssertNil(PreparedVocabulary.levels(" , "))
    }

    func testPracticeAfterMidnightStartsANewDailyCountAndKeepsTheStreak() {
        let yesterday = LearningEngine.markKnown(.empty, wordId: "first", today: "2026-10-19")
        let today = LearningEngine.normalizeForDate(yesterday, today: "2026-10-20")
        XCTAssertEqual(today.studiedToday, 0)
        let practiced = LearningEngine.markKnown(today, wordId: "second", today: "2026-10-20")
        XCTAssertEqual(practiced.studiedToday, 1)
        XCTAssertEqual(practiced.streak, 2)
        XCTAssertEqual(practiced.lastStudyDate, "2026-10-20")
    }

    func testScannedCopyKeepsItsOwnMeaningInItsBank() {
        let core = [word("core-1", "bright", "明亮的")]
        let scanned = WordBanks.buildScannedWords([.init(meaningZh: "聰明的", partOfSpeech: "a", word: "bright")], coreWords: core, stamp: "scan")
        let created = CustomSetState.empty.creatingSet(named: "Lesson", now: "2026-10-19T00:00:00Z")
        let state = created.state.addingCustomWords(scanned, toSet: created.id)
        let all = WordBanks.mergeCustomWords(base: core, custom: state.customWords, includeBankCopies: true)
        XCTAssertEqual(WordBanks.words(of: state.sets.first, in: all).first?.meaningZh, "聰明的")
        XCTAssertEqual(WordBanks.mergeCustomWords(base: core, custom: state.customWords).count, 1)
    }

    func testNewerCustomEditWinsRegardlessOfMergeOrder() {
        let created = CustomSetState.empty.creatingSet(named: "Lesson", now: "2026-10-19T00:00:00Z")
        let original = created.state.addingCustomWords([word("own", "quiet", "安靜的")], toSet: created.id, now: "2026-10-19T00:01:00Z")
        var changed = original.customWords[0]
        changed.word = "silent"
        changed.meaningZh = "無聲的"
        let edited = original.editingWord(changed, now: "2026-10-19T00:02:00Z")
        for states in [[original, edited], [edited, original]] {
            let merged = CustomSetState.merge(states)
            XCTAssertEqual(merged.customWords.count, 1)
            XCTAssertEqual(merged.customWords[0].word, "silent")
            XCTAssertEqual(merged.customWords[0].meaningZh, "無聲的")
        }
    }

    func testDeleteCanBeRestoredAfterCloudMerge() {
        let created = CustomSetState.empty.creatingSet(named: "Lesson", now: "2026-10-19T00:00:00Z")
        let original = created.state.sets[0]
        let deleted = created.state.deletingSet(created.id, now: "2026-10-19T00:01:00Z")
        let restored = deleted.restoringSet(original, now: "2026-10-19T00:02:00Z")
        XCTAssertEqual(CustomSetState.merge([deleted, restored]).sets.map(\.id), [created.id])
    }

    func testQuizShowsOneMeaningAndExcludesOverlappingAlternatives() {
        let words = [
            word("1", "bright", "明亮的；聰明的"),
            word("2", "clever", "聰明的"),
            word("3", "quiet", "安靜的；平靜的"),
            word("4", "warm", "溫暖的；熱情的"),
            word("5", "gentle", "溫柔的"),
        ]
        let options = QuizBuilder.options(vocabulary: PreparedVocabulary(words), wordId: "1", seed: "single", concise: true)
        XCTAssertEqual(options.count, 4)
        XCTAssertEqual(options.filter(\.correct).map(\.text), ["明亮的"])
        XCTAssertFalse(options.contains { $0.text.contains("；") || $0.text == "聰明的" })
        let reverse = QuizBuilder.options(vocabulary: PreparedVocabulary(words), wordId: "1", seed: "single", mode: .word, concise: true)
        XCTAssertFalse(reverse.contains { $0.text == "clever" })
    }

    /// "Very suitable" is no wrong answer to "suitable", nor is a word whose
    /// further meaning is the one asked for.
    func testQuizLeavesOutNearlyTheSameMeaning() {
        var oust = word("3", "oust", "驅逐")
        oust.supplementalMeaningZh = "適合的"
        let words = [word("1", "suitable", "適合的"), word("2", "ideal", "很適合的"), oust,
                     word("4", "warm", "溫暖的"), word("5", "gentle", "溫柔的"), word("6", "quiet", "安靜的")]
        for seed in 0..<20 {
            for mode in [QuizAnswerMode.meaning, .word] {
                let options = QuizBuilder.options(vocabulary: PreparedVocabulary(words), wordId: "1", seed: "\(seed)", mode: mode, concise: true)
                XCTAssertEqual(options.count, 4)
                XCTAssertFalse(options.contains { ["很適合的", "驅逐", "ideal", "oust"].contains($0.text) })
            }
        }
        // Too few other words: a near one stands in rather than a missing option.
        let few = QuizBuilder.options(vocabulary: PreparedVocabulary(Array(words.prefix(4))), wordId: "1", seed: "s", concise: true)
        XCTAssertEqual(Set(few.map(\.text)), ["適合的", "很適合的", "驅逐", "溫暖的"])
    }

    func testMockExamGuessesDoNotFillTheReviews() {
        let today = "2026-12-28"
        let guessed = LearningEngine.markExamAnswer(.empty, wordId: "new", correct: false, today: today)
        XCTAssertNil(guessed.words["new"].flatMap { $0.status == .new ? nil : $0 })
        XCTAssertEqual(guessed.lastStudyDate, today)
        // Known after all: it counts. Learned and forgotten: it comes back.
        XCTAssertEqual(LearningEngine.markExamAnswer(.empty, wordId: "new", correct: true, today: today).words["new"]?.status, .mastered)
        let learned = LearningEngine.markKnown(.empty, wordId: "old", today: "2026-12-01")
        XCTAssertEqual(LearningEngine.markExamAnswer(learned, wordId: "old", correct: false, today: today).words["old"]?.status, .review)
    }

    /// Monday and TV are written as English writes them, and typing them in
    /// lowercase still counts. An exam never asks for an abbreviation, whose
    /// capitals would give it away.
    func testWordsKeepTheirCapitals() throws {
        let words = BundledWords.words
        let monday = try XCTUnwrap(words.first { $0.word == "Monday" })
        let tv = try XCTUnwrap(words.first { $0.word == "TV" })
        XCTAssertEqual(Spelling.check("monday", word: monday.word), .correct)
        XCTAssertNotNil(Cloze.sentence(for: tv))
        let pool = ExamPool(words)
        XCTAssertNil(ExamQuestions.make(for: tv, pool: pool, seed: "a"))
        for word in words.prefix(900) {
            for option in ExamQuestions.make(for: word, pool: pool, seed: "caps", style: .cap)?.options ?? [] {
                XCTAssertFalse(["monday", "tv", "TV", "april", "christmas"].contains(option), option)
            }
        }
    }

    func testPartOfSpeechReadsAsInTextbooks() {
        XCTAssertEqual(PartOfSpeech.label("a"), "adj.")
        XCTAssertEqual(PartOfSpeech.label("a / n"), "adj. / n.")
        XCTAssertEqual(PartOfSpeech.label("n / vt / vi"), "n. / v.")
        XCTAssertEqual(PartOfSpeech.label("vt / vi / n"), "v. / n.")
        XCTAssertEqual(PartOfSpeech.label("vt"), "vt.")
        XCTAssertEqual(PartOfSpeech.label("adj."), "adj.")
        XCTAssertEqual(PartOfSpeech.label("word"), "")
        // The learner's own way, and the Taiwan Mandarin list's.
        XCTAssertEqual(PartOfSpeech.label("名詞"), "名詞")
        XCTAssertEqual(PartOfSpeech.label("m.w."), "m.w.")
        XCTAssertEqual(PartOfSpeech.label(""), "")
    }

    private func word(_ id: String, _ english: String, _ chinese: String) -> WordEntry {
        WordEntry(id: id, word: english, partOfSpeech: "a", pronunciation: "", meaningZh: chinese,
                  example: "", exampleZh: "", group: "Core 1")
    }
}
