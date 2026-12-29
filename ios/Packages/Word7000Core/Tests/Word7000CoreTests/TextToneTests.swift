import XCTest
@testable import Word7000Core

final class TextToneTests: XCTestCase {
    func testEveryTextColourReadsOnEveryPaper() {
        XCTAssertEqual(TextTone.contrast(0x000000, 0xFFFFFF), 21, accuracy: 0.01)
        for tone in TextTone.all {
            for paper in TextTone.papers {
                for (name, text, under) in [("day", tone.light, paper.light), ("night", tone.dark, paper.dark)] {
                    let ratio = TextTone.contrast(text, under)
                    XCTAssertGreaterThanOrEqual(ratio, 4.5, String(format: "%@: %06X on %06X is %.2f", name, text, under, ratio))
                }
            }
        }
    }

    func testTheTipsTonesReadOnTheirPaper() {
        for tone in TextTone.onPeach {
            XCTAssertGreaterThanOrEqual(TextTone.contrast(tone.light, TextTone.peach.light), 4.5)
            XCTAssertGreaterThanOrEqual(TextTone.contrast(tone.dark, TextTone.peach.dark), 4.5)
        }
    }

    func testTheWordsOnAKeyReadOnItsColour() {
        for key in TextTone.keys {
            XCTAssertGreaterThanOrEqual(TextTone.contrast(TextTone.keyInk.light, key.light), 4.5, String(format: "%06X", key.light))
            XCTAssertGreaterThanOrEqual(TextTone.contrast(TextTone.keyInk.dark, key.dark), 4.5, String(format: "%06X", key.dark))
        }
    }

    /// Large handwriting: 3:1 is enough, on every paper of the collage.
    func testTheRedPenReadsOnEveryPaper() {
        for paper: UInt32 in [0xF2F4EC, 0xFBF8F2, 0xF2CDB0, 0xDDB04E, 0xDCE5D0] {
            XCTAssertGreaterThanOrEqual(TextTone.contrast(TextTone.redPen.light, paper), 3.5, String(format: "%06X", paper))
        }
        for paper: UInt32 in [0x31352E, 0x37332C, 0x634231, 0x6E5524, 0x3D4F38] {
            XCTAssertGreaterThanOrEqual(TextTone.contrast(TextTone.redPen.dark, paper), 3.5, String(format: "%06X", paper))
        }
    }
}
