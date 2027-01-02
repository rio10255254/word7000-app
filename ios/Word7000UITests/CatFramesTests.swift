import XCTest

/// The cat's movements laid out frame by frame, to look over by eye.
final class CatFramesTests: XCTestCase {
    func testHabits() {
        lay(["groom", "scratch", "eat", "beg", "stretch", "knead", "shake", "nod", "pounce", "chatter", "turnPage", "peek", "slowBlink", "nuzzle", "card",
             "awake", "asleep", "weak", "faint"])
    }

    /// Each of its things, from going over to coming back.
    func testUses() {
        lay(["leaf", "cactus", "yarn", "mouse", "grass", "post", "photo", "painting"].map { "use-\($0)" })
    }

    /// The year at its window, and what it wears on the days that are kept.
    func testTheYear() {
        lay(["seasons", "festivals"])
    }

    /// Everything that can be had has a name, a picture and something to say.
    func testGoods() {
        let app = lay("goods")
        XCTAssertEqual(app.staticTexts["cat-goods"].label, "complete")
        XCTAssertFalse(app.staticTexts["MISSING"].exists)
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
        for name in names { lay(name).terminate() }
    }

    private func lay(_ name: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestingReset", "-uiTestingLight", "-uiTestingCatFrames", name]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "cat-frames").firstMatch.waitForExistence(timeout: 10), name)
        snap(app, name)
        return app
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        let directory = URL(fileURLWithPath: home).appendingPathComponent("word7000-screenshots")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("catframes-" + name + ".png"))
    }
}
