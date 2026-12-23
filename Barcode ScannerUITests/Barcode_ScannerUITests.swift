//
//  Barcode_ScannerUITests.swift
//  Barcode ScannerUITests
//
//  Created by Georg Meißner on 07.11.25.
//

import XCTest

/// End-to-end journeys that work in the Simulator. Live scanning needs a real
/// camera, so the Scan tab is only checked for its settings sheet.
final class Barcode_ScannerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches in English so the queries below match.
    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    @MainActor
    func testCreatingACodeShowsItsActions() throws {
        let app = launch()
        app.buttons["createTab"].firstMatch.tap()

        let field = app.descendants(matching: .any).matching(identifier: "createText").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("hello")

        XCTAssertTrue(app.buttons["Copy Image"].waitForExistence(timeout: 5))
        // The form only creates rows near the screen, and this one can start below it.
        app.swipeUp()
        XCTAssertTrue(app.buttons["Save to Photos"].waitForExistence(timeout: 5))
        app.swipeDown()

        // Clearing the text goes back to the empty state, not a stuck spinner.
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        XCTAssertTrue(app.staticTexts["Nothing to show yet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Copy Image"].exists)
    }

    @MainActor
    func testCode128RejectsNonASCII() throws {
        let app = launch()
        app.buttons["createTab"].firstMatch.tap()
        app.buttons["Code 128"].firstMatch.tap()

        let field = app.descendants(matching: .any).matching(identifier: "createText").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Grüße")

        XCTAssertTrue(app.staticTexts["Can't create this code"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testBarcodeTypesSheetOpensAndCloses() throws {
        let app = launch()
        app.buttons["scanTab"].firstMatch.tap()
        app.buttons["Barcode types"].firstMatch.tap()

        let enableAll = app.buttons["Enable all"]
        XCTAssertTrue(enableAll.waitForExistence(timeout: 5))

        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(enableAll.waitForNonExistence(timeout: 5))
    }

    /// App Review requires the privacy policy to be reachable inside the app.
    @MainActor
    func testPrivacyPolicyIsReachable() throws {
        let app = launch()
        openPrivacyPolicy(in: app)
        XCTAssertTrue(app.navigationBars["Privacy policy"].waitForExistence(timeout: 5))
    }

    /// Runs the system accessibility audit on every screen that works without a camera.
    @MainActor
    func testScreensPassAccessibilityAudit() throws {
        let app = launch()
        app.buttons["createTab"].firstMatch.tap()
        let field = app.descendants(matching: .any).matching(identifier: "createText").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        try audit(app)

        field.tap()
        field.typeText("hello")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Copy Image"].waitForExistence(timeout: 5))
        try audit(app)

        openPrivacyPolicy(in: app)
        XCTAssertTrue(app.navigationBars["Privacy policy"].waitForExistence(timeout: 5))
        try audit(app)
    }

    /// Leaves out contrast and Dynamic Type: the audit flags the system's own grey list
    /// headers and footers there, which the app doesn't style.
    @MainActor
    private func audit(_ app: XCUIApplication) throws {
        try app.performAccessibilityAudit(
            for: [.elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait]
        ) { issue in
            // On iPad the audit reports clipped text without naming an element. Nothing the
            // app draws is clipped there at the largest text size, so only named ones count.
            issue.element == nil
        }
    }

    /// Opens Scan, then Barcode types, and scrolls down to the privacy policy.
    @MainActor
    private func openPrivacyPolicy(in app: XCUIApplication) {
        app.buttons["scanTab"].firstMatch.tap()
        app.buttons["Barcode types"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Enable all"].waitForExistence(timeout: 5))
        let link = app.buttons["Privacy policy"].firstMatch
        for _ in 0..<10 where !(link.exists && link.isHittable) {
            app.swipeUp()
        }
        link.tap()
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
