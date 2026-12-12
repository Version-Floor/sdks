import XCTest

/// Drives the example app against `tools/stub-server.mjs`; `scripts/ui-smoke.sh` starts the stub.
final class SmokeTests: XCTestCase {
    private var stub: String {
        ProcessInfo.processInfo.environment["VG_STUB_URL"] ?? "http://127.0.0.1:8799"
    }

    override func setUp() {
        continueAfterFailure = false
    }

    private func setFixture(_ name: String) {
        let done = expectation(description: "stub set")
        URLSession.shared.dataTask(with: URL(string: "\(stub)/__set?fixture=\(name)")!) { _, response, error in
            XCTAssertNil(error)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 10)
    }

    /// A version no earlier run used, so the cache record on the simulator starts empty.
    private func freshVersion() -> String { "1.0.\(Int(Date().timeIntervalSince1970))" }

    private func launch(version: String, presenter: Bool, forceCheckOnActive: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-VGBaseURL", stub, "-VGAppVersion", version]
        if presenter { app.launchArguments += ["-VGUseUIKitPresenter", "YES"] }
        if forceCheckOnActive { app.launchArguments += ["-VGForceCheckOnActive", "YES"] }
        app.launch()
        return app
    }

    /// A tap near the top edge lands on the scrim, outside the centered card.
    private func tapScrim(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).tap()
    }

    private func forceUpdateCase(presenter: Bool) {
        setFixture("force_update")
        let app = launch(version: freshVersion(), presenter: presenter, forceCheckOnActive: true)
        let title = app.staticTexts["Update required"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Update"].exists)

        tapScrim(app)
        XCTAssertTrue(title.exists)
        XCTAssertTrue(app.buttons["Update"].exists)
        XCTAssertFalse(app.buttons["Check now"].isHittable)
        // The presenter hides the host windows from VoiceOver. XCUITest still lists SwiftUI content marked
        // accessibilityHidden on the iOS 26.0 runtime, so the modifier case is not asserted here.
        if presenter {
            XCTAssertFalse(app.buttons["Check now"].exists)
            XCTAssertFalse(app.staticTexts["status"].exists)
        }

        app.swipeDown()
        XCTAssertTrue(title.exists)
        XCTAssertTrue(app.buttons["Update"].exists)

        setFixture("ok")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.activate()
        XCTAssertTrue(app.buttons["Check now"].waitForExistence(timeout: 15))
        XCTAssertTrue(title.waitForNonExistence(timeout: 15))
        // XCUITest computes no hit point for SwiftUI buttons once accessibilityHidden is lifted (iOS 26.0),
        // so the modifier case proves the host works with a real tap at the button instead of isHittable.
        if presenter { XCTAssertTrue(app.buttons["Check now"].isHittable) }
        setFixture("force_update")
        app.buttons["Check now"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 15))
    }

    /// A focused host text field loses the keyboard when a blocking screen comes up.
    private func focusCase(presenter: Bool) throws {
        setFixture("ok")
        let app = launch(version: freshVersion(), presenter: presenter)
        let field = app.textFields["note"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        try XCTSkipUnless(app.keyboards.element.waitForExistence(timeout: 5), "no software keyboard on this simulator")
        setFixture("force_update")
        app.buttons["Check now"].tap()
        XCTAssertTrue(app.staticTexts["Update required"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.keyboards.element.waitForNonExistence(timeout: 5))
    }

    func testBlockingScreenTakesFocusWithModifier() throws { try focusCase(presenter: false) }

    func testBlockingScreenTakesFocusWithUIKitPresenter() throws { try focusCase(presenter: true) }

    func testForceUpdateWithModifier() { forceUpdateCase(presenter: false) }

    func testForceUpdateWithUIKitPresenter() { forceUpdateCase(presenter: true) }

    func testMaintenanceScrimTapLeavesTheDialogUp() {
        setFixture("maintenance_with_link")
        let app = launch(version: freshVersion(), presenter: false)
        let title = app.staticTexts["Down for maintenance"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        tapScrim(app)
        XCTAssertTrue(title.exists)
        XCTAssertTrue(app.buttons["Status page"].exists)
        XCTAssertFalse(app.buttons["Check now"].isHittable)
    }

    func testSoftUpdateDismissalSurvivesRelaunch() {
        setFixture("soft_update")
        let version = freshVersion()
        let app = launch(version: version, presenter: false)
        let title = app.staticTexts["Update available"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        app.buttons["Later"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))

        app.terminate()
        let again = launch(version: version, presenter: false)
        let status = again.staticTexts["status"]
        XCTAssertTrue(status.waitForExistence(timeout: 15))
        let settled = NSPredicate(format: "label CONTAINS 'softUpdate'")
        wait(for: [expectation(for: settled, evaluatedWith: status)], timeout: 15)
        XCTAssertFalse(again.staticTexts["Update available"].exists)
    }
}
