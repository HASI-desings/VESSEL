import XCTest

/// UI tests run against an isolated VESSEL_HOME so they never touch real user data
/// and never download anything.
final class VESSELUITests: XCTestCase {
    private var home: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        home = FileManager.default.temporaryDirectory.appendingPathComponent("VESSEL-UITest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["VESSEL_HOME"] = home.path
        app.launchEnvironment["VESSEL_UITEST"] = "1"
        app.launchArguments = arguments
        app.launch()
        return app
    }

    func testOnboardingNavigation() throws {
        let app = launch(["-VESSELResetOnboarding"])

        let getStarted = app.buttons["onboarding.getStarted"]
        XCTAssertTrue(getStarted.waitForExistence(timeout: 20), "Welcome step should show a Get Started button")
        getStarted.click()

        let systemTitle = app.staticTexts["onboarding.systemCheck.title"]
        XCTAssertTrue(systemTitle.waitForExistence(timeout: 10), "System check step should appear")

        // Back returns to the welcome step.
        app.buttons["onboarding.back"].click()
        XCTAssertTrue(getStarted.waitForExistence(timeout: 10))

        // Forward again; on Apple Silicon runners with Rosetta the check passes and we can continue.
        getStarted.click()
        XCTAssertTrue(systemTitle.waitForExistence(timeout: 10))
        let continueButton = app.buttons["onboarding.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
        if continueButton.isEnabled {
            continueButton.click()
            XCTAssertTrue(app.staticTexts["onboarding.runtime.title"].waitForExistence(timeout: 10),
                          "Runtime step should appear after the system check")
            XCTAssertTrue(app.buttons["onboarding.runtime.download"].exists, "Runtime is not downloaded in UI tests")
            app.buttons["onboarding.back"].click()
            XCTAssertTrue(systemTitle.waitForExistence(timeout: 10))
        }
    }

    func testOnboardingResumesAtSavedStep() throws {
        // Write a saved state as if the user quit during the toolkit step.
        let state = #"{"step":"systemCheck","completed":false,"toolkitSkipped":false}"#
        try Data(state.utf8).write(to: home.appendingPathComponent("onboarding.json"))
        let app = launch([])
        XCTAssertTrue(app.staticTexts["onboarding.systemCheck.title"].waitForExistence(timeout: 20),
                      "Onboarding should resume where the user left off")
    }

    func testEmptyLibraryState() throws {
        let app = launch(["-VESSELSkipOnboarding"])
        let empty = app.descendants(matching: .any)["library.emptyState"]
        XCTAssertTrue(empty.waitForExistence(timeout: 20), "A fresh install should show the empty library state")
        XCTAssertTrue(app.staticTexts["Your library is empty"].exists)
        XCTAssertTrue(app.buttons["library.addGame"].firstMatch.exists)
    }

    func testAddGameSheetOpens() throws {
        let app = launch(["-VESSELSkipOnboarding"])
        let add = app.buttons["library.addGame"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        add.click()
        XCTAssertTrue(app.buttons["launcher.steam"].waitForExistence(timeout: 10), "Store launchers should be listed")
        XCTAssertTrue(app.buttons["launcher.epic"].exists)
    }
}
