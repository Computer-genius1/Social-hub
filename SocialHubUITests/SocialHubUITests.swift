import XCTest

/// Drives the real app in the simulator: launch, every main screen, opening a hub
/// full screen and closing it with the floating X.
final class SocialHubUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    func testHomeScreenShowsDefaultHubs() {
        XCTAssertTrue(element("hub-youtube").waitForExistence(timeout: 10))
        // Status labels as on Android: hubs start signed out.
        let notSignedIn = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "NOT SIGNED IN")).firstMatch
        XCTAssertTrue(notSignedIn.exists)
        for id in ["tiktok", "instagram", "x", "facebook", "discord"] {
            XCTAssertTrue(element("hub-\(id)").exists, "missing \(id) tile")
        }
        XCTAssertTrue(element("settings").exists)
        app.swipeUp()
        XCTAssertTrue(element("hub-reddit").waitForExistence(timeout: 5))
        XCTAssertTrue(element("add-hub").exists)
        XCTAssertTrue(element("mega-post").exists)
    }

    func testSettingsOpensAndCloses() {
        XCTAssertTrue(element("settings").waitForExistence(timeout: 10))
        element("settings").tap()
        XCTAssertTrue(app.staticTexts["Digital Wellbeing"].waitForExistence(timeout: 5))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(element("hub-youtube").waitForExistence(timeout: 5))
    }

    func testAddHubListsMoreNetworks() {
        app.swipeUp()
        XCTAssertTrue(element("add-hub").waitForExistence(timeout: 10))
        element("add-hub").tap()
        XCTAssertTrue(app.staticTexts["Threads"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Add Custom Hub"].exists)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(element("add-hub").waitForExistence(timeout: 5))
    }

    func testMegaPostOpensAndCloses() {
        app.swipeUp()
        XCTAssertTrue(element("mega-post").waitForExistence(timeout: 10))
        element("mega-post").tap()
        XCTAssertTrue(app.staticTexts["Photos & video"].waitForExistence(timeout: 5))
        // Typing a post shows the Social Hub signature that's added after the text.
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Hello")
        let signature = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "This post was made with Social Hub")).firstMatch
        XCTAssertTrue(signature.waitForExistence(timeout: 5))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(element("mega-post").waitForExistence(timeout: 5))
    }

    func testHubOpensFullScreenAndClosesWithX() {
        XCTAssertTrue(element("hub-youtube").waitForExistence(timeout: 10))
        element("hub-youtube").tap()
        let close = element("browser-close")
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        // The X sits in the bottom-right corner of the screen.
        let frame = close.frame
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.midX, screen.width * 0.6)
        XCTAssertGreaterThan(frame.midY, screen.height * 0.75)
        close.tap()
        // The browser slides away; wait for it to be gone.
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: close)
        wait(for: [gone], timeout: 10)
        XCTAssertTrue(element("hub-youtube").isHittable)

        // Reopening uses the kept-alive web view; it must open and close the same way.
        element("hub-youtube").tap()
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        let goneAgain = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: close)
        wait(for: [goneAgain], timeout: 10)
    }

    // MARK: - Screenshots for review (saved on the CI machine, not checked)

    private func snap(_ name: String) {
        let dir = URL(fileURLWithPath: "/tmp/socialhub-shots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: dir.appendingPathComponent("\(device)-\(name).png"))
    }

    /// iOS shows a one-time "slide to type" tip over the keyboard on a fresh
    /// simulator; close it so it doesn't cover the screen.
    private func dismissKeyboardTip() {
        let continueButton = app.buttons["Continue"]
        if continueButton.waitForExistence(timeout: 2) { continueButton.tap() }
    }

    func testCaptureScreens() {
        XCTAssertTrue(element("hub-youtube").waitForExistence(timeout: 10))
        sleep(1)
        snap("1-home")

        element("settings").tap()
        XCTAssertTrue(app.staticTexts["Digital Wellbeing"].waitForExistence(timeout: 5))
        sleep(1)
        snap("2-settings")
        app.buttons["Close"].firstMatch.tap()

        app.swipeUp()
        XCTAssertTrue(element("add-hub").waitForExistence(timeout: 5))
        snap("3-home-bottom")
        element("add-hub").tap()
        XCTAssertTrue(app.staticTexts["Add Custom Hub"].waitForExistence(timeout: 5))
        sleep(1)
        snap("4-add-hub")
        app.buttons["Close"].firstMatch.tap()

        XCTAssertTrue(element("mega-post").waitForExistence(timeout: 5))
        element("mega-post").tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        dismissKeyboardTip()
        editor.typeText("Sunrise hike done before breakfast.")
        dismissKeyboardTip()
        sleep(1)
        snap("5-mega-post")
        // Close the keyboard, then scroll to the hub list.
        XCTAssertTrue(element("editor-done").exists)
        element("editor-done").tap()
        sleep(1)
        app.swipeUp()
        sleep(1)
        snap("6-mega-post-destinations")
        app.buttons["Close"].firstMatch.tap()

        // YouTube, because some sites (Reddit) block the data-centre machines CI runs on.
        app.swipeDown()
        XCTAssertTrue(element("hub-youtube").waitForExistence(timeout: 5))
        element("hub-youtube").tap()
        XCTAssertTrue(element("browser-close").waitForExistence(timeout: 10))
        sleep(6)
        snap("7-browser")
        element("browser-close").tap()
    }
}
