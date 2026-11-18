import XCTest

/// Drives the app like a person would (in the Simulator, with a pretend camera) and saves screenshots.
final class TeleprompterUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-resetSettings", "-fakeCamera"]
        app.launch()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shot(_ name: String) {
        let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
    }

    private func offset() -> Int { Int(el("prompterBox").value as? String ?? "") ?? -1 }

    func testScrollSpeedDragResize() throws {
        let box = el("prompterBox")
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        sleep(1)
        shot("01-portrait")
        print("BOX portrait", box.frame)

        // Play: after ~3 s at 150 wpm we should have moved.
        el("playButton").tap()
        sleep(3)
        let moved = offset()
        print("OFFSET after 3s", moved)
        XCTAssertGreaterThan(moved, 30)
        shot("02-scrolling")
        el("playButton").tap()
        let paused = offset()
        sleep(1)
        XCTAssertEqual(paused, offset(), "should be paused")

        let pad = el("touchPad")
        print("PAD", pad.frame)
        // Swipe up on the words: they scroll, the box stays put.
        let before = el("touchPad").frame
        let start = el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.6))
        let o1 = offset()
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -100)))
        sleep(2)
        print("OFFSET after swipe up", o1, "->", offset())
        XCTAssertGreaterThan(offset() - o1, 60, "swiping up should scroll the words")
        XCTAssertEqual(pad.frame.minY, before.minY, accuracy: 2, "box should not move when scrolling")
        let o2 = offset()
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 60)))
        sleep(2)
        XCTAssertLessThan(offset(), o2, "swiping down should scroll back")

        // Swipe mostly sideways (a bit down): the box moves, the words don't.
        // (The box is full width, so it can only actually go down.)
        let o4 = offset()
        let s2 = el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))
        s2.press(forDuration: 0.05, thenDragTo: s2.withOffset(CGVector(dx: 90, dy: 50)))
        sleep(1)
        XCTAssertEqual(pad.frame.minY - before.minY, 50, accuracy: 15, "sideways drag should move the box")
        XCTAssertEqual(offset(), o4, "sideways drag should not scroll")

        // Hold still, then drag down: the box moves (doesn't scroll).
        let b1 = pad.frame
        let o3 = offset()
        let s3 = el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4))
        s3.press(forDuration: 0.6, thenDragTo: s3.withOffset(CGVector(dx: 0, dy: 150)))
        sleep(1)
        print("PAD after hold-drag", pad.frame)
        XCTAssertEqual(pad.frame.minY - b1.minY, 150, accuracy: 25)
        XCTAssertEqual(offset(), o3, "hold-drag should not scroll")
        XCTAssertFalse(el("inlineEditor").exists, "a hold should not open the editor")

        // Drag the corner: narrower and taller.
        let handle = el("resizeHandle")
        let b2 = pad.frame
        let h0 = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        h0.press(forDuration: 0.15, thenDragTo: h0.withOffset(CGVector(dx: -80, dy: 100)))
        sleep(1)
        print("BOX after resize", box.frame)
        XCTAssertEqual(pad.frame.width - b2.width, -80, accuracy: 25)
        XCTAssertEqual(pad.frame.height - b2.height, 100, accuracy: 25)
        shot("03-moved-resized")

        // Speed buttons.
        el("speedUp").tap()
        XCTAssertEqual(el("speedValue").value as? String, "155")
        el("speedDown").tap(); el("speedDown").tap()
        XCTAssertEqual(el("speedValue").value as? String, "145")

        // Type a huge speed.
        el("speedValue").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "2500")
        app.alerts.buttons["Set"].tap()
        XCTAssertEqual(el("speedValue").value as? String, "2500")
    }

    func testEditAndPaste() throws {
        let box = el("prompterBox")
        XCTAssertTrue(box.waitForExistence(timeout: 5))

        // Tap the words → edit right in the box.
        el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let editor = app.textViews["inlineEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertFalse(el("settingsButton").exists, "buttons hide while editing")
        sleep(1)
        editor.typeText("ZEBRA ")
        shot("12-inline-edit")
        el("editDoneButton").tap()
        XCTAssertFalse(editor.exists)
        XCTAssertTrue(el("settingsButton").exists)

        el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertTrue((editor.value as? String ?? "").contains("ZEBRA"), "edit was saved")
        el("editDoneButton").tap()

        // Double-tap → whole script becomes the clipboard.
        UIPasteboard.general.string = "Pasted words only."
        el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleTap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        sleep(1)
        shot("13-pasted")
        XCTAssertFalse(editor.exists, "double-tap shouldn't open the editor")
        el("touchPad").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertEqual(editor.value as? String, "Pasted words only.")
    }

    func testRecordFlow() throws {
        el("recordButton").tap()
        XCTAssertTrue(el("countdown").waitForExistence(timeout: 2))
        shot("04-countdown")
        XCTAssertTrue(el("recordingTimer").waitForExistence(timeout: 5))
        sleep(2)
        XCTAssertGreaterThan(offset(), 0, "auto-scroll should start with recording")
        shot("05-recording")
        el("recordButton").tap()
        XCTAssertTrue(el("toast").waitForExistence(timeout: 3))
        XCTAssertFalse(el("recordingTimer").exists)
    }

    func testSettingsAndBlack() throws {
        el("settingsButton").tap()
        XCTAssertTrue(el("doneButton").waitForExistence(timeout: 3))
        sleep(1)
        shot("06-settings")
        app.swipeUp(); app.swipeUp()
        shot("07-settings-fonts")
        el("doneButton").tap()
        el("settingsButton").tap()
        XCTAssertTrue(app.buttons["Black"].waitForExistence(timeout: 3))
        app.buttons["Black"].tap()
        el("doneButton").tap()
        sleep(1)
        shot("08-black-portrait")
        XCTAssertFalse(el("recordButton").exists)
    }

    func testLandscapeBothWays() throws {
        // Home button/indicator on the right → camera on the left → buttons on the right.
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shot("09-landscape-camera-left")
        let box = el("prompterBox"), gear = el("settingsButton")
        print("LANDSCAPE L box", box.frame, "gear", gear.frame)
        XCTAssertGreaterThan(gear.frame.minX, box.frame.maxX)
        XCTAssertLessThan(box.frame.minY, 30, "words should hug the top")

        XCUIDevice.shared.orientation = .landscapeRight
        sleep(2)
        shot("10-landscape-camera-right")
        print("LANDSCAPE R box", box.frame, "gear", gear.frame)
        XCTAssertLessThan(gear.frame.maxX, box.frame.minX)

        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        shot("11-back-to-portrait")
    }
}
