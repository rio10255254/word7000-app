import XCTest
@testable import Word7000Core

final class ListeningSetTests: XCTestCase {
    private let today = "2026-12-25"
    private func word(_ id: String) -> WordEntry {
        WordEntry(id: id, word: id, partOfSpeech: "n.", pronunciation: "", meaningZh: "", example: "", exampleZh: "", group: "Core 1")
    }

    func testTodaysWordsThenTheMissedThenTheOnesComingUp() {
        var state = ProgressState()
        state.words = [
            "a": WordProgress(status: .mastered, dueDate: "2026-12-28", lastStudied: "2026-12-14", stage: 4),
            "b": WordProgress(status: .review, reviewCount: 1, dueDate: today, lastStudied: "2026-12-24", stage: 0),
            "c": WordProgress(status: .mastered, dueDate: "2026-12-29", lastStudied: "2026-12-15", stage: 4),
            "d": WordProgress(status: .mastered, dueDate: "2027-01-01", lastStudied: today, stage: 3),
            "e": WordProgress(status: .review, reviewCount: 4, dueDate: today, lastStudied: "2026-12-24", stage: 0),
            "f": WordProgress(status: .mastered, dueDate: "2026-12-26", lastStudied: "2026-12-12", stage: 4),
            "g": WordProgress(favorite: true),
        ]
        XCTAssertEqual(ListeningSet.pick(words: "abcdefgh".map { word(String($0)) }, state: state, today: today), ["d", "e", "b", "f", "a"])
        XCTAssertEqual(ListeningSet.pick(words: [word("g")], state: state, today: today), [])
    }

    func testAtMostTwenty() {
        let words = (0..<30).map { word("w\($0)") }
        var state = ProgressState()
        for word in words { state = LearningEngine.markKnown(state, wordId: word.id, today: today) }
        XCTAssertEqual(ListeningSet.pick(words: words, state: state, today: today).count, 20)
    }

    func testNotSureWhileListeningIsNotStudying() {
        var state = LearningEngine.markKnown(ProgressState(), wordId: "a", today: "2026-12-24", changedAt: "2026-12-24T01:00:00.000Z")
        state = LearningEngine.normalizeForDate(state, today: today)
        let flagged = LearningEngine.flagUnsure(state, wordId: "a", today: today, changedAt: "2026-12-25T01:00:00.000Z")
        XCTAssertEqual(flagged.words["a"]?.status, .review)
        XCTAssertEqual(flagged.words["a"]?.reviewCount, 1)
        XCTAssertEqual(flagged.words["a"]?.lastStudied, "2026-12-24")
        XCTAssertEqual([flagged.studiedToday, flagged.streak], [state.studiedToday, state.streak])
        XCTAssertEqual(flagged.lastStudyDate, state.lastStudyDate)
        // A word already missed, or never studied, is left alone.
        XCTAssertEqual(LearningEngine.flagUnsure(flagged, wordId: "a", today: today), flagged)
        XCTAssertEqual(LearningEngine.flagUnsure(state, wordId: "zzz", today: today), state)

        let back = LearningEngine.unflag(flagged, wordId: "a", to: state.words["a"]!, changedAt: "2026-12-25T01:01:00.000Z")
        XCTAssertEqual(back.words["a"]?.status, .mastered)
        XCTAssertEqual(back.words["a"]?.stage, state.words["a"]?.stage)
        // The flag may have reached the cloud already; taking it back wins.
        XCTAssertEqual(LearningEngine.merge([back, flagged]).words["a"]?.status, .mastered)
    }
}
