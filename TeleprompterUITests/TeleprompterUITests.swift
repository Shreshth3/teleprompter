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

        // Hold and drag the box down.
        let before = box.frame
        let start = box.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4))
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 150)))
        sleep(1)
        print("BOX after drag", box.frame)
        XCTAssertEqual(box.frame.minY - before.minY, 150, accuracy: 25)

        // Drag the corner: narrower and taller.
        let handle = el("resizeHandle")
        let b2 = box.frame
        let h0 = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        h0.press(forDuration: 0.15, thenDragTo: h0.withOffset(CGVector(dx: -80, dy: 100)))
        sleep(1)
        print("BOX after resize", box.frame)
        XCTAssertEqual(box.frame.width - b2.width, -80, accuracy: 25)
        XCTAssertEqual(box.frame.height - b2.height, 100, accuracy: 25)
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
        box.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let editor = app.textViews["inlineEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertFalse(el("settingsButton").exists, "buttons hide while editing")
        sleep(1)
        editor.typeText("ZEBRA ")
        shot("12-inline-edit")
        el("editDoneButton").tap()
        XCTAssertFalse(editor.exists)
        XCTAssertTrue(el("settingsButton").exists)

        box.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertTrue((editor.value as? String ?? "").contains("ZEBRA"), "edit was saved")
        el("editDoneButton").tap()

        // Double-tap → whole script becomes the clipboard.
        UIPasteboard.general.string = "Pasted words only."
        box.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleTap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        sleep(1)
        shot("13-pasted")
        XCTAssertFalse(editor.exists, "double-tap shouldn't open the editor")
        box.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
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
