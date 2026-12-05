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
        app.tabBars.buttons["Create"].firstMatch.tap()

        let field = app.descendants(matching: .any).matching(identifier: "createText").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("hello")

        XCTAssertTrue(app.buttons["Copy Image"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save to Photos"].exists)

        // Clearing the text goes back to the empty state, not a stuck spinner.
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        XCTAssertTrue(app.staticTexts["Nothing to show yet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Copy Image"].exists)
    }

    @MainActor
    func testCode128RejectsNonASCII() throws {
        let app = launch()
        app.tabBars.buttons["Create"].firstMatch.tap()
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
        app.tabBars.buttons["Scan"].firstMatch.tap()
        app.buttons["Barcode types"].firstMatch.tap()

        let enableAll = app.buttons["Enable all"]
        XCTAssertTrue(enableAll.waitForExistence(timeout: 5))

        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(enableAll.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
