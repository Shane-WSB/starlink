import XCTest

final class Navigation: XCTestCase {
    @MainActor func testRemote() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Exercise the manual prompt without making a public request.
        app.launchArguments += ["-DisableDailyOrbits", "YES"]
        app.launch()
        let remote = XCUIRemote.shared
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        XCTAssertTrue(app.buttons["Overview"].waitForExistence(timeout: 12))
        capture("Overview")
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Network traffic"].waitForExistence(timeout: 4))
        capture("Traffic")
        remote.press(.down)
        XCTAssertTrue(app.buttons["15 min"].hasFocus)
        remote.press(.left)
        XCTAssertTrue(app.buttons["5 min"].hasFocus)
        capture("TimeRange")
        remote.press(.select)
        remote.press(.left)
        XCTAssertTrue(app.buttons["1 min"].hasFocus)
        remote.press(.select)
        remote.press(.up)
        XCTAssertTrue(app.buttons["Traffic"].hasFocus)
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Outage history"].waitForExistence(timeout: 4))
        capture("Outages")
        if app.buttons["Older"].exists {
            remote.press(.down)
            XCTAssertTrue(app.buttons["Older"].hasFocus)
            remote.press(.select)
            XCTAssertTrue(app.buttons["Newer"].isEnabled)
            capture("Older")
            if app.buttons["Older"].hasFocus { remote.press(.left) }
            XCTAssertTrue(app.buttons["Newer"].hasFocus)
            remote.press(.select)
            XCTAssertFalse(app.buttons["Newer"].isEnabled)
            remote.press(.up)
            XCTAssertTrue(app.buttons["Outages"].hasFocus)
        }
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Dish health"].waitForExistence(timeout: 4))
        capture("Dish")
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Obstruction map"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Sky View"].hasFocus)
        XCTAssertTrue(app.staticTexts["Estimated satellites"].exists)
        if app.buttons["Refresh orbits"].waitForExistence(timeout: 3) {
            capture("SkyView")
            remote.press(.down)
            XCTAssertTrue(app.buttons["Refresh orbits"].hasFocus)
            remote.press(.select)
            XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 4))
            remote.press(.menu)
            XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 4))
            capture("AfterCancel")
            if app.buttons["Refresh orbits"].hasFocus { remote.press(.up) }
            capture("AfterUp")
            XCTAssertTrue(app.buttons["Sky View"].hasFocus)
        }
        remote.press(.left)
        XCTAssertTrue(app.buttons["Dish"].hasFocus)
    }
}
