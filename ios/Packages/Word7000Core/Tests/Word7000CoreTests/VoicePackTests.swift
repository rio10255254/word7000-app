import XCTest
@testable import Word7000Core

final class VoicePackTests: XCTestCase {
    private func little<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }

    private func pack(_ clips: [(UInt64, Data)]) -> Data {
        let sorted = clips.sorted { $0.0 < $1.0 }
        var data = Data("WCV1".utf8) + little(UInt32(sorted.count))
        var offset = 8 + 16 * sorted.count
        for clip in sorted {
            data += little(clip.0) + little(UInt32(offset)) + little(UInt32(clip.1.count))
            offset += clip.1.count
        }
        return sorted.reduce(data) { $0 + $1.1 }
    }

    /// Fixed so the script and the app can never drift apart.
    func testKeysMatchTheScript() {
        XCTAssertEqual(VoicePack.fileName(VoicePack.key("adapt", language: "en-US")), "2570e7bec4304696")
        XCTAssertEqual(VoicePack.fileName(VoicePack.key(" 習慣\n", language: "zh-TW")), "cfc2a820f83c8e23")
        XCTAssertNotEqual(VoicePack.key("adapt", language: "en-US"), VoicePack.key("adapt", language: "zh-TW"))
    }

    func testEveryClipIsFoundAndNothingElse() throws {
        let clips = (0..<200).map { (VoicePack.key("word \($0)", language: "en-US"), Data("clip \($0)".utf8)) }
        let pack = try XCTUnwrap(VoicePack(data: pack(clips)))
        XCTAssertEqual(pack.count, 200)
        for clip in clips {
            XCTAssertTrue(pack.contains(clip.0))
            XCTAssertEqual(pack.clip(clip.0), clip.1)
        }
        XCTAssertFalse(pack.contains(VoicePack.key("word 200", language: "en-US")))
        XCTAssertNil(pack.clip(VoicePack.key("word 1", language: "zh-TW")))
    }

    func testABrokenFileIsNoPack() throws {
        XCTAssertNil(VoicePack(data: Data()))
        XCTAssertNil(VoicePack(data: Data("nope0000".utf8)))
        let whole = pack([(1, Data("a".utf8)), (2, Data("b".utf8))])
        XCTAssertNil(VoicePack(data: whole.prefix(20)))
        // Cut short after its index: what is missing is just not there.
        let cut = try XCTUnwrap(VoicePack(data: whole.dropLast()))
        XCTAssertEqual(cut.clip(1), Data("a".utf8))
        XCTAssertNil(cut.clip(2))
        XCTAssertEqual(VoicePack(data: pack([]))?.count, 0)
    }
}
