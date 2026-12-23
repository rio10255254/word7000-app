import XCTest
@testable import Word7000Core

final class TodaysWordUseTests: XCTestCase {
    private func word(_ id: String, _ text: String? = nil, part: String = "v") -> WordEntry {
        WordEntry(id: id, word: text ?? id, partOfSpeech: part, pronunciation: "", meaningZh: "意思",
                  example: "", exampleZh: "", group: "Core 1")
    }

    // MARK: Hearing the word

    func testTheWordInASentenceCounts() {
        XCTAssertEqual(TodaysWordUse.check(heard: "I need to adapt to the new menu.", word: "adapt"), .used)
        XCTAssertEqual(TodaysWordUse.check(heard: "Can I ADAPT this recipe?", word: "adapt"), .used)
    }

    func testAnotherFormCountsToo() {
        XCTAssertEqual(TodaysWordUse.check(heard: "She adapted quickly to the job", word: "adapt"), .usedOtherForm)
        XCTAssertEqual(TodaysWordUse.check(heard: "He is studying at the cafe", word: "study"), .usedOtherForm)
        XCTAssertTrue(TodaysWordUse.Verdict.usedOtherForm.counts)
    }

    func testTheWordAloneIsNotASentence() {
        XCTAssertEqual(TodaysWordUse.check(heard: "adapt", word: "adapt"), .tooShort)
        XCTAssertEqual(TodaysWordUse.check(heard: "adapt it", word: "adapt"), .tooShort)
        XCTAssertFalse(TodaysWordUse.Verdict.tooShort.counts)
    }

    func testALookAlikeOrAPartIsNotTheWord() {
        XCTAssertEqual(TodaysWordUse.check(heard: "I want to adopt a cat today", word: "adapt"), .missing)
        XCTAssertEqual(TodaysWordUse.check(heard: "The adaptation was great fun", word: "adapt"), .missing)
        XCTAssertEqual(TodaysWordUse.check(heard: "", word: "adapt"), .missing)
    }

    func testPunctuationAndApostrophesDoNotGetInTheWay() {
        XCTAssertEqual(TodaysWordUse.check(heard: "Well, I can't, adapt! Not today.", word: "adapt"), .used)
        XCTAssertEqual(TodaysWordUse.check(heard: "It's a well-known fact, right", word: "well-known"), .used)
    }

    func testReadingTheExampleOutIsNotAnOwnSentence() {
        let example = "Kai poured hot tea into the clay cup carefully."
        XCTAssertEqual(TodaysWordUse.check(heard: "Kai poured hot tea into the clay cup carefully", word: "into", example: example), .copied)
        // Recognition mishears a name, or the end is dropped: still the example.
        XCTAssertEqual(TodaysWordUse.check(heard: "Guy poured hot tea into the clay cup carefully", word: "into", example: example), .copied)
        XCTAssertEqual(TodaysWordUse.check(heard: "Kai poured hot tea into the clay", word: "into", example: example), .copied)
        XCTAssertFalse(TodaysWordUse.Verdict.copied.counts)
        // Their own, or the example made their own.
        XCTAssertEqual(TodaysWordUse.check(heard: "I walked into the shop", word: "into", example: example), .used)
        XCTAssertEqual(TodaysWordUse.check(heard: "I walk to work", word: "walk", example: "I walk to school."), .used)
        XCTAssertEqual(TodaysWordUse.check(heard: "I walk to school because the bus is always late", word: "walk", example: "I walk to school."), .used)
        XCTAssertEqual(TodaysWordUse.check(heard: "I walk to school", word: "walk", example: ""), .used)
    }

    // MARK: Which words to offer

    func testWordsToTalkAboutComeBeforeGlueWords() {
        let words = [word("into", part: "prep"), word("could", part: "aux"), word("out", part: "a / adv / prep"),
                     word("very", part: "a / adv"), word("menu", part: "n"), word("order", part: "n / vt / vi")]
        func studied(_ ids: [String], on day: String) -> [String: WordProgress] {
            Dictionary(uniqueKeysWithValues: ids.map { ($0, WordProgress(status: .mastered, lastStudied: day, stage: 3)) })
        }
        let today = "2026-11-05"
        let mixed = ProgressState(words: studied(["into", "could", "out", "very", "menu", "order"], on: today))
        XCTAssertEqual(Set(TodaysWordUse.pick(words: words, state: mixed, today: today, preferred: ["into", "could"])), ["menu", "order"])
        // Only glue today: those are still today's words.
        let glue = ProgressState(words: studied(["into", "could"], on: today).merging(studied(["menu"], on: "2026-11-01")) { a, _ in a })
        XCTAssertEqual(Set(TodaysWordUse.pick(words: words, state: glue, today: today)), ["into", "could"])
    }

    func testTodaysKnownWordsComeFirstInTheRoutinesOrder() {
        let words = ["a", "b", "c", "d", "e"].map { word($0) }
        let state = ProgressState(words: [
            "a": WordProgress(status: .review, lastStudied: "2026-11-05", stage: 0),
            "b": WordProgress(status: .mastered, lastStudied: "2026-11-05", stage: 3),
            "c": WordProgress(status: .mastered, lastStudied: "2026-11-05", stage: 3),
            "d": WordProgress(status: .mastered, lastStudied: "2026-11-04", stage: 3),
        ])
        XCTAssertEqual(TodaysWordUse.pick(words: words, state: state, today: "2026-11-05", preferred: ["c", "a", "b"]), ["c", "b", "a"])
    }

    func testWithoutTodaysWordsTheMostRecentAreOffered() {
        let words = ["a", "b", "c", "d"].map { word($0) }
        let state = ProgressState(words: [
            "a": WordProgress(status: .mastered, lastStudied: "2026-10-01", stage: 3),
            "b": WordProgress(status: .mastered, lastStudied: "2026-11-03", stage: 3),
            "c": WordProgress(status: .review, lastStudied: "2026-11-04", stage: 0),
            "d": WordProgress(status: .mastered, lastStudied: "2026-11-02", stage: 3),
        ])
        XCTAssertEqual(TodaysWordUse.pick(words: words, state: state, today: "2026-11-05"), ["c", "b", "d"])
    }

    func testPhrasesAndNewWordsAreNotOffered() {
        let words = [word("p", "look after"), word("n", "novel"), word("k", "keep")]
        let state = ProgressState(words: [
            "p": WordProgress(status: .mastered, lastStudied: "2026-11-05", stage: 3),
            "k": WordProgress(status: .mastered, lastStudied: "2026-11-05", stage: 3),
        ])
        XCTAssertEqual(TodaysWordUse.pick(words: words, state: state, today: "2026-11-05"), ["k"])
        XCTAssertEqual(TodaysWordUse.pick(words: words, state: ProgressState(), today: "2026-11-05"), [])
    }
}
