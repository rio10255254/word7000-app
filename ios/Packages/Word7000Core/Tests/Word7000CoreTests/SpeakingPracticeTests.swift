import XCTest
@testable import Word7000Core

final class SpeakingPracticeTests: XCTestCase {
    func testEveryReviewedQuestionHasARealPairedAnswer() {
        XCTAssertEqual(SpeakingPractice.entries.count, 600)
        XCTAssertEqual(Set(SpeakingPractice.entries.map(\.id)).count, 600)
        XCTAssertEqual(Set(SpeakingPractice.entries.map(\.question)).count, 600)
        for entry in SpeakingPractice.entries {
            XCTAssertFalse(entry.question.isEmpty, entry.word)
            XCTAssertNil(entry.question.range(of: "\\p{Han}", options: .regularExpression), entry.word)
            XCTAssertTrue(entry.answerEn.lowercased().components(separatedBy: CharacterSet.letters.inverted).contains(entry.word.lowercased()), entry.word)
            for part in entry.keywordZh.components(separatedBy: "…") {
                XCTAssertTrue(entry.answerZh.contains(part), entry.word)
            }
            XCTAssertFalse(entry.answerEn.contains("I would add one personal reason"))
            XCTAssertFalse(entry.answerZh.contains("我會再補上一個"))
        }
    }

    func testEveryExpandedWordHasPairedCardsInBothLanguages() throws {
        let byWord = Dictionary(uniqueKeysWithValues: BundledWords.words.map { ($0.word, $0) })
        for entry in SpeakingPractice.entries {
            let word = try XCTUnwrap(byWord[entry.word], entry.word)
            let english = try XCTUnwrap(SpeakingPractice.card(for: word, mode: .english), entry.word)
            let chinese = try XCTUnwrap(SpeakingPractice.card(for: word, mode: .chinese), entry.word)
            XCTAssertEqual(english.question, entry.question)
            // Learners of Chinese read the question in Chinese, with the English to hand.
            XCTAssertEqual(chinese.question, try XCTUnwrap(entry.questionZh, entry.word))
            XCTAssertEqual(chinese.questionGloss, entry.question)
            // Learners of English can tap the question to read it in Chinese.
            XCTAssertEqual(english.questionGloss, entry.questionZh)
            XCTAssertEqual(english.referenceAnswer, entry.answerEn)
            XCTAssertEqual(chinese.referenceAnswer, entry.answerZh)
            XCTAssertEqual(chinese.referenceTranslation, english.referenceAnswer)
            XCTAssertEqual(english.referenceTranslation, chinese.referenceAnswer)
            XCTAssertEqual(chinese.keyword, entry.keywordZh)
            XCTAssertNotEqual(english.referenceAnswer, word.example, entry.word)
        }
    }

    func testExampleExercisesCanBeReadInTheLearnersOwnLanguage() throws {
        let word = try XCTUnwrap(BundledWords.words.first { !$0.example.isEmpty })
        let english = SpeakingPractice.exampleExercise(for: word, mode: .english)
        let chinese = SpeakingPractice.exampleExercise(for: word, mode: .chinese)
        XCTAssertEqual(english.questionGloss, chinese.question)
        XCTAssertEqual(chinese.questionGloss, english.question)
    }

    func testExpandedQuestionsSurviveLevelFiltersAndRandomSessions() {
        let candidates = SpeakingPractice.candidates(from: BundledWords.words, activity: .questions)
        XCTAssertEqual(candidates.count, 600)
        XCTAssertEqual(Set(candidates.map(\.group)).count, 14)
        for group in Set(BundledWords.words.map(\.group)) {
            let scoped = candidates.filter { $0.group == group }
            XCTAssertFalse(scoped.isEmpty, group)
            let session = QuizBuilder.session(words: scoped, count: 10, seed: "speaking-expanded-" + group)
            XCTAssertEqual(session.count, min(10, scoped.count))
            XCTAssertEqual(Set(session.map(\.id)).count, session.count)
            XCTAssertTrue(session.allSatisfy { SpeakingPractice.entry(for: $0) != nil })
        }
        let first = QuizBuilder.session(words: candidates, count: 10, seed: "speaking-expanded-first")
        let second = QuizBuilder.session(words: candidates, count: 10, seed: "speaking-expanded-second")
        XCTAssertNotEqual(first.map(\.id), second.map(\.id))
        XCTAssertTrue((first + second).contains { (Int($0.id.dropFirst()) ?? 0) > 100 })
    }

    func testOpenQuestionsAreAllQuestionsWhileThereAreEnough() {
        let open = SpeakingPractice.openSession(from: BundledWords.words, recent: [], count: 10, seed: "open")
        XCTAssertEqual(open.count, 10)
        XCTAssertEqual(Set(open.map(\.word.id)).count, 10)
        XCTAssertTrue(open.allSatisfy { $0.activity == .questions && SpeakingPractice.entry(for: $0.word) != nil })
        // Too few questions (a small scanned bank): examples make up the count.
        let withQuestion = BundledWords.words.filter { SpeakingPractice.entry(for: $0) != nil }.prefix(2)
        let withoutQuestion = BundledWords.words.filter { SpeakingPractice.entry(for: $0) == nil }.prefix(3)
        let small = SpeakingPractice.openSession(from: Array(withQuestion + withoutQuestion), recent: [], count: 10, seed: "open")
        XCTAssertEqual(small.map(\.activity), [.questions, .questions, .examples, .examples, .examples])
        XCTAssertTrue(SpeakingPractice.openSession(from: [], recent: [], count: 10).isEmpty)
    }

    func testOnePracticeMixesQuestionsAndExamples() {
        let mixed = SpeakingPractice.mixedSession(from: BundledWords.words, recent: [], count: 10, seed: "mixed")
        XCTAssertEqual(mixed.count, 10)
        XCTAssertEqual(Set(mixed.map(\.word.id)).count, 10)
        XCTAssertEqual(mixed.first?.activity, .questions)
        XCTAssertEqual(mixed.filter { $0.activity == .questions }.count, 6)
        XCTAssertTrue(mixed.filter { $0.activity == .questions }.allSatisfy { SpeakingPractice.entry(for: $0.word) != nil })
        // A bank with no reviewed questions still gets example prompts.
        let noQuestions = BundledWords.words.filter { SpeakingPractice.entry(for: $0) == nil }.prefix(3)
        let examplesOnly = SpeakingPractice.mixedSession(from: Array(noQuestions), recent: [], count: 10, seed: "mixed")
        XCTAssertEqual(examplesOnly.count, 3)
        XCTAssertTrue(examplesOnly.allSatisfy { $0.activity == .examples })
        XCTAssertTrue(SpeakingPractice.mixedSession(from: [], recent: [], count: 10).isEmpty)
    }

    func testAboutQuestionAndBothLanguagesUseReviewedAnswers() throws {
        let word = try XCTUnwrap(BundledWords.words.first { $0.word == "about" })
        let english = try XCTUnwrap(SpeakingPractice.card(for: word, mode: .english))
        let chinese = try XCTUnwrap(SpeakingPractice.card(for: word, mode: .chinese))
        XCTAssertEqual(english.question, "What is a topic you can talk about for a long time?")
        XCTAssertEqual(chinese.referenceAnswer, english.referenceTranslation)
        XCTAssertEqual(chinese.referenceTranslation, english.referenceAnswer)
        XCTAssertEqual(chinese.keyword, "關於")
        XCTAssertNotEqual(english.referenceAnswer, word.example)
    }

    func testCustomMeaningDoesNotBorrowAnUnrelatedQuestion() throws {
        var word = try XCTUnwrap(BundledWords.words.first { $0.word == "about" })
        word.id = "scan-about-local"
        word.meaningZh = "大約"
        XCTAssertNil(SpeakingPractice.card(for: word, mode: .chinese))
    }

    func testQuestionsNeverSilentlyTurnIntoAnExampleExercise() throws {
        var custom = try XCTUnwrap(BundledWords.words.first { $0.word == "about" })
        custom.id = "scan-about-local"
        custom.meaningZh = "大約"
        XCTAssertTrue(SpeakingPractice.candidates(from: [custom], activity: .questions).isEmpty)
        XCTAssertEqual(SpeakingPractice.candidates(from: [custom], activity: .examples), [custom])
        XCTAssertFalse(SpeakingPractice.candidates(from: BundledWords.words, activity: .questions).isEmpty)
    }

    func testBothPracticeChoicesSurviveSaving() throws {
        for activity in SpeakingPractice.Activity.allCases {
            let data = try JSONEncoder().encode(activity)
            XCTAssertEqual(try JSONDecoder().decode(SpeakingPractice.Activity.self, from: data), activity)
        }
    }

    func testSpeakingProtectsStreakWithoutInflatingWordGoal() {
        let first = LearningEngine.recordPracticeDay(.empty, today: "2026-10-18")
        let next = LearningEngine.recordPracticeDay(first, today: "2026-10-19")
        XCTAssertEqual(next.streak, 2)
        XCTAssertEqual(next.studiedToday, 0)
        XCTAssertEqual(LearningEngine.recordPracticeDay(next, today: "2026-10-19").streak, 2)
    }

    func testChinesePronunciationKeepsTonesAndSeparators() {
        #if canImport(Darwin) || os(Linux)
        XCTAssertEqual(ChineseDisplay.pronunciationWithTones("我的；你好"), "wǒ de；nǐ hǎo")
        XCTAssertEqual(ChineseDisplay.pronunciationWithTones("調整"), "tiáo zhěng")
        XCTAssertEqual(ChineseDisplay.pronunciationWithTones("為了；因為；為什麼"), "wèi le；yīn wèi；wèi shén me")
        #endif
    }

    func testSessionsPreferQuestionsNotPractisedRecently() {
        let candidates = SpeakingPractice.candidates(from: BundledWords.words, activity: .questions)
        var recent: [String] = []
        var asked = Set<String>()
        for round in 0..<60 {
            let session = SpeakingPractice.session(from: candidates, recent: recent, count: 10, seed: "round-\(round)")
            XCTAssertEqual(session.count, 10)
            XCTAssertEqual(Set(session.map(\.id)).count, 10)
            XCTAssertTrue(asked.isDisjoint(with: session.map(\.id)), "round \(round) repeated a question")
            for word in session {
                asked.insert(word.id)
                recent = SpeakingPractice.remembering(word.id, in: recent)
            }
            // Nothing within the remembered window comes back.
            if asked.count >= SpeakingPractice.recentLimit { asked = Set(recent) }
        }
        XCTAssertEqual(recent.count, SpeakingPractice.recentLimit)
    }

    func testSmallScopesRefillWithTheLongestAgoPractisedWords() {
        let words = Array(BundledWords.words.prefix(12))
        let recent = words.prefix(10).map(\.id)
        let session = SpeakingPractice.session(from: words, recent: recent, count: 5, seed: "small")
        XCTAssertEqual(Set(session.map(\.id)), Set([words[10].id, words[11].id, words[0].id, words[1].id, words[2].id]))
        XCTAssertEqual(SpeakingPractice.session(from: Array(words.prefix(3)), recent: recent, count: 10, seed: "tiny").count, 3)
        XCTAssertEqual(SpeakingPractice.remembering(words[0].id, in: recent).last, words[0].id)
        XCTAssertEqual(SpeakingPractice.remembering(words[0].id, in: recent).count, 10)
    }

    func testSpeechPreferencesSavedBeforeAutoSpeakStillDecode() throws {
        let old = #"{"speed":"slow","englishVoiceID":"voice"}"#
        let decoded = try JSONDecoder().decode(SpeechPreferences.self, from: Data(old.utf8))
        XCTAssertEqual(decoded, SpeechPreferences(englishVoiceID: "voice", speed: .slow))
        XCTAssertNil(decoded.autoSpeak)
    }
}

final class TaiwanSpeakingTests: XCTestCase {
    func testTaiwanMandarinWordsGetTheirOwnChineseQuestion() throws {
        let question = try XCTUnwrap(SpeakingPractice.taiwanQuestions.values.sorted { $0.id < $1.id }.first)
        let word = WordEntry(id: question.id, word: "gloss", partOfSpeech: "n.", pronunciation: "", meaningZh: question.word,
                             example: "", exampleZh: "", group: "Core 6")
        let card = try XCTUnwrap(SpeakingPractice.card(for: word, mode: .chinese))
        XCTAssertEqual(card.question, question.questionZh)
        XCTAssertEqual(card.questionGloss, question.questionEn)
        XCTAssertEqual(card.keyword, question.word)
        XCTAssertTrue(card.referenceAnswer.contains(question.word))
        // A word whose Chinese no longer matches does not borrow the question.
        var changed = word
        changed.meaningZh = "別的詞"
        XCTAssertNil(SpeakingPractice.entry(for: changed).flatMap { $0.id.hasSuffix("-tw") ? $0 : nil })
    }

    func testOpenQuestionsAskAboutWordsAlreadyLearnedThenNearbyOnes() {
        let asked = BundledWords.words.filter { SpeakingPractice.entry(for: $0) != nil }
        let familiar = Set(asked.filter { $0.group == "Core 5" }.prefix(3).map(\.id))
        let session = SpeakingPractice.openSession(from: BundledWords.words, recent: [], count: 5, familiar: familiar, chapter: 1, seed: "a")
        XCTAssertEqual(session.count, 5)
        XCTAssertEqual(Set(session.map(\.word.id)).count, 5)
        XCTAssertEqual(Set(session.prefix(3).map(\.word.id)), familiar)
        XCTAssertTrue(session.dropFirst(3).allSatisfy { $0.word.group == "Core 1" })
        // Asked about lately: others first, then those again rather than none.
        let later = SpeakingPractice.openSession(from: BundledWords.words, recent: Array(familiar), count: 5, familiar: familiar, chapter: 1, seed: "a")
        XCTAssertTrue(familiar.isDisjoint(with: later.map(\.word.id)))
        let few = Array(asked.prefix(3))
        XCTAssertEqual(SpeakingPractice.openSession(from: few, recent: few.map(\.id), count: 3, familiar: Set(few.map(\.id)), chapter: 1).count, 3)
    }

    func testAnOpenerGivesOnlyTheBeginning() {
        XCTAssertEqual(SpeakingPractice.opener(of: "I had to adapt when I entered a new school. It was hard.", chinese: false), "I had to adapt when…")
        XCTAssertEqual(SpeakingPractice.opener(of: "On weekends, I usually, well, sleep in.", chinese: false), "On weekends, I usually…")
        XCTAssertNil(SpeakingPractice.opener(of: "I like tea. It helps.", chinese: false))
        // Not in the middle of a phrase; no beginning beats a broken one.
        XCTAssertNil(SpeakingPractice.opener(of: "I do one tiny part first, such as opening the file.", chinese: false))
        XCTAssertEqual(SpeakingPractice.opener(of: "沒喝的話，上班會很想睡覺。", chinese: true), "沒喝的話，…")
        XCTAssertNil(SpeakingPractice.opener(of: "我每天早上都喝一杯咖啡。", chinese: true))
        let openers = SpeakingPractice.entries.filter { SpeakingPractice.opener(of: $0.answerEn, chinese: false) != nil }
        XCTAssertGreaterThan(openers.count * 10, SpeakingPractice.entries.count * 9, "most questions have a beginning to offer")
        // Never the whole answer.
        for entry in SpeakingPractice.entries {
            if let opener = SpeakingPractice.opener(of: entry.answerEn, chinese: false) { XCTAssertLessThan(opener.count, entry.answerEn.count / 2 + 12) }
        }
    }
}
