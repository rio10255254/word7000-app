import XCTest

/// The cat's movements laid out frame by frame, to look over by eye.
final class CatFramesTests: XCTestCase {
    func testHabits() {
        lay(["groom", "scratch", "eat", "beg", "stretch", "knead", "shake", "nod", "pounce", "chatter", "turnPage", "peek", "slowBlink", "nuzzle", "card",
             "awake", "asleep", "weak", "faint"])
    }

    func testRooms() {
        lay(["room-stretching", "room-watching", "room-sunbathing", "room-reading", "room-sleeping", "room-listening", "room-playing", "room-hungry", "room-weak"])
    }

    /// The home screen widget, day after day.
    func testWidget() {
        lay(["widget", "widget-dark"])
    }

    func testFilm() {
        lay(["watching", "sleeping"].flatMap { room in (0..<3).map { "film-\(room)-\($0)" } })
    }

    private func lay(_ names: [String]) {
        for name in names {
            let app = XCUIApplication()
            app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingCatFrames", name]
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "cat-frames").firstMatch.waitForExistence(timeout: 10), name)
            snap(app, name)
            app.terminate()
        }
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("catframes-" + name + ".png"))
    }
}
