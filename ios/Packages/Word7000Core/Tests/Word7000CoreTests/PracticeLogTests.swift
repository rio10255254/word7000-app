import XCTest
@testable import Word7000Core

final class PracticeLogTests: XCTestCase {
    private let today = "2026-12-29"
    private let kinds: [PracticeKind] = [.missed, .spelling, .quiz, .meaning, .mockExam, .rolePlay, .questions]

    func testTheScoreIsWhatATeacherWrites() {
        var log = PracticeLog()
        log.note(.quiz, right: 8, total: 10, today: today)
        XCTAssertEqual(log[.quiz]?.score, "8/10")
        XCTAssertEqual(log[.quiz]?.isFull, false)
        log.note(.quiz, right: 10, total: 10, today: today)
        XCTAssertEqual(log[.quiz]?.isFull, true)
        // A round with nothing asked leaves the last mark alone.
        log.note(.quiz, right: 0, total: 0, today: today)
        XCTAssertEqual(log[.quiz]?.score, "10/10")
        log.note(.rolePlay, today: today)
        XCTAssertNil(log[.rolePlay]?.score)
        XCTAssertTrue(log.doneToday(.rolePlay, today: today))
        XCTAssertFalse(log.doneToday(.rolePlay, today: "2026-12-30"))
    }

    func testTheSuggestionFollowsWhatIsNeededMost() {
        var log = PracticeLog()
        func next(shaky: Int = 0, exam: (Int, Int)? = nil) -> PracticeLog.Suggestion? {
            log.suggestion(kinds: kinds, shaky: shaky, unfinishedExam: exam.map { (answered: $0.0, total: $0.1) }, today: today)
        }
        XCTAssertEqual(next(shaky: 9, exam: (12, 50)), .init(kind: .mockExam, reason: .unfinished(answered: 12, total: 50)))
        XCTAssertEqual(next(shaky: 9), .init(kind: .missed, reason: .shaky(9)))
        XCTAssertEqual(next(shaky: 3), .init(kind: .spelling, reason: .untried), "a few shaky words do not come first")

        log.note(.missed, today: today)
        XCTAssertEqual(next(shaky: 9)?.kind, .spelling, "the shaky words were done today")

        log.note(.spelling, right: 9, total: 10, today: "2026-12-20")
        log.note(.quiz, right: 4, total: 10, today: "2026-12-28")
        XCTAssertEqual(next(), .init(kind: .quiz, reason: .weak(PracticeMark(day: "2026-12-28", right: 4, total: 10))))

        log.note(.quiz, right: 9, total: 10, today: "2026-12-28")
        for kind in [PracticeKind.meaning, .rolePlay, .questions] { log.note(kind, right: 9, total: 10, today: "2026-12-27") }
        XCTAssertEqual(next(), .init(kind: .spelling, reason: .rested(days: 9)))
    }

    func testEverythingDoneTodayStillSuggestsSomething() {
        var log = PracticeLog()
        for kind in kinds { log.note(kind, right: kind == .meaning ? 5 : 10, total: 10, today: today) }
        XCTAssertEqual(log.suggestion(kinds: kinds, shaky: 0, unfinishedExam: nil, today: today), .init(kind: .meaning, reason: .again))
        XCTAssertEqual(log.suggestion(kinds: kinds, shaky: 2, unfinishedExam: nil, today: today), .init(kind: .missed, reason: .shaky(2)))
        XCTAssertNil(PracticeLog().suggestion(kinds: [], shaky: 9, unfinishedExam: nil, today: today))
        // The mock exam is never pushed.
        XCTAssertNil(PracticeLog().suggestion(kinds: [.mockExam], shaky: 0, unfinishedExam: nil, today: today))
    }

    func testAMockExamGoesOnWhereItStopped() throws {
        let words = BundledWords.words
        let vocabulary = PreparedVocabulary(words)
        let asked = Array(QuizBuilder.session(words: words, count: 5, seed: "paper"))
        func options() -> [[QuizOption]] {
            asked.map { QuizBuilder.options(vocabulary: vocabulary, wordId: $0.id, seed: "paper", concise: true) }
        }
        let drawn = options()
        var sheet = MockExamSheet(bank: "core", seed: "paper", wordIds: asked.map(\.id),
                                  answers: [0: drawn[0][2].text, 3: drawn[3][0].text, 4: "gone since", 9: "no such question"],
                                  index: 4, secondsLeft: 500, day: "2026-12-26")
        sheet = try JSONDecoder().decode(MockExamSheet.self, from: JSONEncoder().encode(sheet))
        XCTAssertEqual(sheet.answers(among: options()), [0: drawn[0][2], 3: drawn[3][0]], "the same options are drawn again")

        XCTAssertTrue(sheet.canResume(bank: "core", today: today))
        XCTAssertFalse(sheet.canResume(bank: "mine", today: today))
        XCTAssertFalse(sheet.canResume(bank: "core", today: "2027-01-03"), "too old")
        XCTAssertFalse(sheet.canResume(bank: "core", today: "2026-12-25"), "the clock was turned back")
        sheet.secondsLeft = 0
        XCTAssertFalse(sheet.canResume(bank: "core", today: today))
        sheet.secondsLeft = 500
        sheet.answers = [:]
        XCTAssertFalse(sheet.canResume(bank: "core", today: today))
    }
}
