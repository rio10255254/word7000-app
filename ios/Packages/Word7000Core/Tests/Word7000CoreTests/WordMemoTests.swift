import XCTest
@testable import Word7000Core

final class WordMemoTests: XCTestCase {
    private let blank = CustomSetState()

    func testAMemoIsOneShortLine() {
        let state = blank.writingMemo("  re + luck\n運氣又來了  ", for: "w1", now: "2026-12-25T01:00:00.000Z")
        XCTAssertEqual(state.memo(for: "w1"), "re + luck 運氣又來了")
        XCTAssertEqual(WordMemo.clean(String(repeating: "記", count: 200)).count, 80)
        XCTAssertEqual(blank.memo(for: "w1"), "")
        // Nothing written, nothing saved.
        XCTAssertEqual(blank.writingMemo("   ", for: "w1"), blank)
        XCTAssertEqual(state.writingMemo("re + luck 運氣又來了", for: "w1", now: "2027-01-01T00:00:00.000Z"), state)
    }

    func testTheNewestMemoWinsAndAClearedOneStaysCleared() {
        let phone = blank.writingMemo("old", for: "a", now: "2026-12-25T01:00:00.000Z")
            .writingMemo("only here", for: "b", now: "2026-12-25T01:00:00.000Z")
        let pad = blank.writingMemo("new", for: "a", now: "2026-12-25T02:00:00.000Z")
        for merged in [CustomSetState.merge([phone, pad]), CustomSetState.merge([pad, phone])] {
            XCTAssertEqual(merged.memo(for: "a"), "new")
            XCTAssertEqual(merged.memo(for: "b"), "only here")
        }
        let cleared = pad.writingMemo("", for: "a", now: "2026-12-25T03:00:00.000Z")
        XCTAssertEqual(CustomSetState.merge([cleared, phone]).memo(for: "a"), "")
        XCTAssertNil(CustomSetState.merge([blank, nil]).notes)
    }

    /// An earlier version knows no memos and writes the sets back without them.
    func testAMemoDroppedByAnEarlierVersionIsPutBack() throws {
        let local = blank.writingMemo("mine", for: "a", now: "2026-12-25T01:00:00.000Z")
        let old = try JSONDecoder().decode(CustomSetState.self, from: Data(#"{"customWords":[],"sets":[],"deletedSetIds":{}}"#.utf8))
        XCTAssertNil(old.notes)
        let cloud = SupabaseClient.Profile(found: true, progress: ProgressState(), customSets: old)
        let merged = CloudSync.merge(localProgress: ProgressState(), localSets: local, cloud: cloud, today: "2026-12-25")
        XCTAssertEqual(merged.customSets.memo(for: "a"), "mine")
        XCTAssertTrue(merged.uploadCustomSets)
        // Without memos nothing new is written into the saved file.
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(blank), as: UTF8.self).contains("notes"))
    }
}
