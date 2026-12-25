import XCTest
@testable import Word7000Core

final class ReminderWordTests: XCTestCase {
    private let today = "2026-12-25"
    private func word(_ id: String) -> WordEntry {
        WordEntry(id: id, word: id, partOfSpeech: "n.", pronunciation: "", meaningZh: "", example: "", exampleZh: "", group: "Core 1")
    }
    private func state(_ words: [String: (misses: Int, due: String)], last: String = "2026-12-24") -> ProgressState {
        var state = ProgressState()
        state.lastStudyDate = last
        for (id, saved) in words {
            state.words[id] = WordProgress(status: .mastered, reviewCount: saved.misses, dueDate: saved.due, lastStudied: "2026-12-20", stage: 2)
        }
        return state
    }
    private func pick(_ state: ProgressState) -> ReminderWord? {
        ReminderWord.pick(words: state.words.keys.sorted().map(word), state: state, today: today) { $0.word }
    }

    func testTheMostForgottenWaitingWordIsAskedAbout() {
        let saved = state(["a": (1, "2026-12-20"), "b": (3, "2026-12-25"), "c": (3, "2026-12-23"), "d": (9, "2026-12-30"), "e": (0, "2026-12-01"),
                           "responsibilities": (8, "2026-12-20")])
        XCTAssertEqual(pick(saved), ReminderWord(wordId: "c", misses: 3))
    }

    func testNobodyForgottenStillAsksTheLongestWaiting() {
        let saved = state(["a": (0, "2026-12-25"), "b": (0, "2026-12-21"), "c": (0, "2026-12-30"), "d": (0, "2026-12-30"), "e": (0, "2026-12-30")])
        XCTAssertEqual(pick(saved), ReminderWord(wordId: "b", misses: 0))
    }

    func testAfterStudyingItIsTomorrowsWord() {
        let words = ["a": (2, "2026-12-26"), "b": (5, "2026-12-27"), "c": (0, "2026-12-30"), "d": (0, "2026-12-30"), "e": (0, "2026-12-30")]
        XCTAssertNil(pick(state(words)))
        XCTAssertEqual(pick(state(words, last: today))?.wordId, "a")
    }

    func testABeginnerKeepsTheUsualText() {
        XCTAssertNil(pick(state(["a": (3, "2026-12-20"), "b": (3, "2026-12-20")])))
        XCTAssertNil(pick(ProgressState()))
    }

    func testTheWordInTheLink() throws {
        XCTAssertEqual(ReminderWord.asked(in: try XCTUnwrap(URL(string: "word7000://study?word=%E6%85%A2%E6%85%A2"))), "慢慢")
        XCTAssertNil(ReminderWord.asked(in: try XCTUnwrap(URL(string: "word7000://study"))))
    }
}
