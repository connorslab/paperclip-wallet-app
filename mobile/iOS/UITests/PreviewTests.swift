import XCTest

final class PreviewTests: XCTestCase {
    func testSeedImportAndPersistentReceiveAddress() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        let importButton = app.buttons["import-seed-words"]
        if importButton.waitForExistence(timeout: 5) {
            importButton.tap()
            let words = app.textViews["import-seed"]
            XCTAssertTrue(words.waitForExistence(timeout: 5))
            words.tap()
            let seed = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
            var entered = ""
            for word in seed.split(separator: " ") {
                let next = entered.isEmpty ? String(word) : " " + word
                words.typeText(next)
                entered += next
                let inputMatches = NSPredicate(format: "value == %@", entered)
                expectation(for: inputMatches, evaluatedWith: words)
                waitForExpectations(timeout: 5)
            }
            let importWallet = app.buttons["Import wallet"]
            expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: importWallet)
            waitForExpectations(timeout: 5)
            for _ in 0..<5 { if importWallet.isHittable { break }; app.swipeUp() }
            importWallet.tap()
        }
        let receive = app.buttons["Receive"]
        XCTAssertTrue(receive.waitForExistence(timeout: 30))
        receive.tap()
        app.buttons["Create receive address"].tap()
        XCTAssertTrue(app.buttons["View full address or request"].waitForExistence(timeout: 10))
        app.buttons["View full address or request"].tap()
        let address = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'bcrt1'")).firstMatch
        XCTAssertTrue(address.waitForExistence(timeout: 10))
        let first = address.label
        app.terminate()
        app.launch()
        XCTAssertTrue(receive.waitForExistence(timeout: 30))
        receive.tap()
        app.buttons["Create receive address"].tap()
        XCTAssertTrue(app.buttons["View full address or request"].waitForExistence(timeout: 10))
        app.buttons["View full address or request"].tap()
        XCTAssertTrue(address.waitForExistence(timeout: 10))
        XCTAssertNotEqual(address.label, first)
        app.buttons["Done"].tap()
        app.tabBars.buttons["Settings"].tap()
        let security = app.buttons["settings-security"]
        for _ in 0..<6 { if security.isHittable { break }; app.swipeUp() }
        security.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Unified sighash · 0x21'")).firstMatch.waitForExistence(timeout: 10))
    }
}
