//
//  AppStoreScreenshotTests.swift
//  Barcode ScannerUITests
//
//  Created by Georg Meißner on 23.12.26.
//

import XCTest

/// Captures App Store screenshots as test attachments.
///
/// Skipped unless `APP_STORE_SCREENSHOTS` is set, because it checks nothing.
/// `APP_STORE_LANGUAGE` picks the language, for example `de-DE`; the default is `en-US`.
/// `AppStore/README.md` has the commands. The Simulator has no camera, so the
/// Scan tab shows the drawn scene from `ScannerDemo.swift`.
final class AppStoreScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["APP_STORE_SCREENSHOTS"] != nil, "Only runs on request")
    }

    @MainActor
    func testCaptureScreenshots() throws {
        let app = XCUIApplication()
        let language = ProcessInfo.processInfo.environment["APP_STORE_LANGUAGE"] ?? "en-US"
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", language.replacingOccurrences(of: "-", with: "_")]
        app.launchArguments += ["-ScannerDemo"]
        app.launch()
        // Queries use identifiers, so this works in every language.
        app.buttons["scanTab"].firstMatch.tap()
        let code = app.buttons["demoCode"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        capture(app, name: "1-scan")
        code.tap()
        Thread.sleep(forTimeInterval: 1)
        capture(app, name: "2-scan-result")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        capture(app, name: "3-scan-details")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["createTab"].firstMatch.tap()

        let field = app.descendants(matching: .any).matching(identifier: "createText").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("https://example.com")
        app.buttons["createDone"].firstMatch.tap()

        for (index, type) in ["QR", "Aztec", "PDF417", "Code 128"].enumerated() {
            app.buttons[type].firstMatch.tap()
            // Rendering is quick; this waits for the crossfade to finish.
            Thread.sleep(forTimeInterval: 1)
            capture(app, name: "\(index + 4)-create-\(type)")
        }

        app.buttons["scanTab"].firstMatch.tap()
        app.buttons["barcodeTypes"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        capture(app, name: "8-barcode-types")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
