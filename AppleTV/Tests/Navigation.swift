import XCTest

final class Navigation: XCTestCase {
    @MainActor func testAppSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-DisableDailyOrbits", "YES"]
        let remote = XCUIRemote.shared
        func select(_ label: String) {
            let button = app.buttons[label]
            XCTAssertTrue(button.hasFocus, label)
            remote.press(.select)
        }
        func openSettings() {
            XCTAssertTrue(app.buttons["Overview"].waitForExistence(timeout: 10))
            for _ in 0..<4 where !app.buttons["Sky View"].hasFocus { remote.press(.right) }
            XCTAssertTrue(app.buttons["Sky View"].hasFocus)
            remote.press(.right)
            XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 4))
            XCTAssertTrue(app.buttons["Settings"].hasFocus)
            remote.press(.up)
            XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
            remote.press(.down)
            remote.press(.down)
            XCTAssertTrue(app.buttons["Edit alerts"].hasFocus)
        }
        func choose(_ title: String) {
            let label = "Preference " + title
            remote.press(.down)
            for _ in 0..<4 where !app.buttons[label].hasFocus { remote.press(.left) }
            for _ in 0..<4 where !app.buttons[label].hasFocus { remote.press(.right) }
            select(label)
            XCTAssertTrue(app.buttons[label].isSelected)
        }
        app.launch()
        openSettings()
        choose("Traffic")
        choose("5 min")
        choose("24-hour")
        XCTAssertFalse(app.buttons["Done"].exists)
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Settings"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
        remote.press(.left)
        XCTAssertTrue(app.buttons["Sky View"].hasFocus)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Traffic"].wait(for: \.hasFocus, toEqual: true, timeout: 10))
        XCTAssertTrue(app.buttons["5 min"].isSelected)
        openSettings()
        XCTAssertTrue(app.buttons["Preference 24-hour"].isSelected)
        choose("Overview")
        choose("15 min")
        choose("Automatic")
        XCTAssertFalse(app.buttons["Done"].exists)
        remote.press(.menu)
    }

    @MainActor func testDashboardAlerts() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-DisableDailyOrbits", "YES"]
        app.launchEnvironment["STARLINK_TAB"] = "settings"
        let remote = XCUIRemote.shared
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        func select(_ name: String) {
            XCTAssertTrue(app.buttons[name].hasFocus, name)
            remote.press(.select)
        }
        app.launch()
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 8))
        remote.press(.up)
        XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        capture("SettingsTab")
        remote.press(.down)
        select("Edit metrics")
        XCTAssertTrue(app.buttons["Position 1"].waitForExistence(timeout: 4))
        capture("Editor")
        select("Position 1")
        remote.press(.down)
        remote.press(.right)
        select("Choose Upload")
        XCTAssertTrue(app.buttons["Choose Upload"].isSelected)
        remote.press(.down)
        remote.press(.right)
        select("Choose Avg. power")
        XCTAssertTrue(app.buttons["Choose Avg. power"].isSelected)
        capture("Power")
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Edit metrics"].waitForExistence(timeout: 4))
        remote.press(.down)
        select("Edit alerts")
        XCTAssertTrue(app.buttons["Delay 5 sec"].waitForExistence(timeout: 4))
        capture("Alerts")
        for _ in 0..<5 where !app.buttons["Delay Off"].hasFocus { remote.press(.left) }
        select("Delay Off")
        XCTAssertTrue(app.buttons["Delay Off"].isSelected)
        for _ in 0..<3 { remote.press(.right) }
        select("Delay 15 sec")
        XCTAssertTrue(app.buttons["Delay 15 sec"].isSelected)
        remote.press(.down)
        if app.buttons["Hide"].hasFocus { remote.press(.left) }
        select("Show")
        remote.press(.down)
        XCTAssertFalse(app.buttons["Done"].exists)
        select("Test alert")
        XCTAssertTrue(
            app.staticTexts["Test banner"].waitForExistence(timeout: 2) || app.otherElements["Test banner"].exists)
        capture("PreviewAlert")
        let restored = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Starlink connection restored")
        ).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 6))
        capture("PreviewRecovery")
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Edit alerts"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
        app.terminate()
        app.launchEnvironment = [:]
        app.launch()
        XCTAssertTrue(app.buttons["Overview"].waitForExistence(timeout: 8))
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Avg. power"))
                .firstMatch.exists)
        capture("CustomOverview")
        app.terminate()
        app.launchEnvironment["STARLINK_TAB"] = "settings"
        app.launch()
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 8))
        remote.press(.up)
        XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        remote.press(.down)
        remote.press(.down)
        select("Edit alerts")
        XCTAssertTrue(app.buttons["Delay 15 sec"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Delay 15 sec"].isSelected)
        remote.press(.left)
        select("Delay 5 sec")
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Edit alerts"].waitForExistence(timeout: 4))
        remote.press(.up)
        select("Edit metrics")
        XCTAssertTrue(app.buttons["Position 1"].waitForExistence(timeout: 4))
        for _ in 0..<3 { remote.press(.down) }
        XCTAssertFalse(app.buttons["Done"].exists)
        select("Reset dashboard")
        XCTAssertTrue(app.buttons["Choose Download"].isSelected)
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Edit metrics"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
    }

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
        XCTAssertFalse(app.staticTexts["Online"].exists)
        capture("Overview")
        let pip = app.buttons["Floating monitor"]
        let gear = app.buttons["Settings"]
        XCTAssertEqual(pip.frame.midY, gear.frame.midY, accuracy: 2)
        XCTAssertGreaterThan(pip.frame.minX, gear.frame.maxX)
        func openSettings() {
            for _ in 0..<5 { remote.press(.right) }
            XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Settings"].hasFocus)
            XCTAssertTrue(app.staticTexts["App version"].label.hasPrefix("Version "))
            remote.press(.up)
            XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        }
        for _ in 0..<6 { remote.press(.right) }
        XCTAssertTrue(pip.wait(for: \.hasFocus, toEqual: true, timeout: 3))
        XCTAssertTrue(gear.isSelected)
        XCTAssertTrue(app.buttons["Customize"].exists)
        XCTAssertEqual(pip.label, "Picture in Picture")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        capture("PiPButton")
        remote.press(.left)
        XCTAssertTrue(gear.hasFocus)
        remote.press(.up)
        XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        capture("Settings")
        remote.press(.select)
        XCTAssertTrue(app.buttons["Vertical"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["App version"].exists)
        capture("Vertical")
        XCTAssertTrue(app.buttons["Vertical"].hasFocus)
        remote.press(.right)
        remote.press(.select)
        XCTAssertTrue(app.buttons["Slim"].isSelected)
        capture("Slim")
        remote.press(.right)
        remote.press(.select)
        XCTAssertTrue(app.buttons["Grid"].isSelected)
        capture("Grid")
        remote.press(.right)
        remote.press(.select)
        XCTAssertTrue(app.buttons["Wide"].isSelected)
        capture("Wide")
        remote.press(.left)
        remote.press(.left)
        remote.press(.left)
        remote.press(.select)
        remote.press(.down)
        remote.press(.right)
        XCTAssertTrue(app.buttons["Blue glass"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.buttons["Blue glass"].isSelected)
        capture("BlueGlass")
        remote.press(.right)
        XCTAssertTrue(app.buttons["Solid"].hasFocus)
        remote.press(.select)
        remote.press(.down)
        if app.buttons["Small"].hasFocus { remote.press(.right) }
        if app.buttons["Standard"].hasFocus { remote.press(.right) }
        XCTAssertTrue(app.buttons["Large"].hasFocus)
        remote.press(.select)
        remote.press(.down)
        if app.buttons["Color"].hasFocus { remote.press(.right) }
        XCTAssertTrue(app.buttons["White"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        remote.press(.select)
        capture("HighContrast")
        XCTAssertFalse(app.buttons["Done"].exists)
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Overview"].waitForExistence(timeout: 10))
        openSettings()
        remote.press(.select)
        XCTAssertTrue(app.buttons["Vertical"].waitForExistence(timeout: 5))
        for name in ["Solid", "Large", "White"] {
            XCTAssertTrue(app.buttons[name].isSelected)
        }
        remote.press(.down)
        XCTAssertTrue(app.buttons["Gray glass"].hasFocus)
        remote.press(.select)
        remote.press(.down)
        XCTAssertTrue(app.buttons["Gray glass"].isSelected)
        XCTAssertFalse(app.otherElements["Glass level"].exists)
        XCTAssertTrue(["Small", "Standard", "Large"].contains { app.buttons[$0].hasFocus })
        capture("GrayGlass")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Overview"].waitForExistence(timeout: 10))
        openSettings()
        remote.press(.select)
        XCTAssertTrue(app.buttons["Vertical"].waitForExistence(timeout: 5))
        remote.press(.down)
        remote.press(.down)
        XCTAssertTrue(app.buttons["Gray glass"].isSelected)
        if app.buttons["Large"].hasFocus { remote.press(.left) }
        if app.buttons["Standard"].hasFocus { remote.press(.left) }
        XCTAssertTrue(app.buttons["Small"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.buttons["Small"].isSelected)
        capture("Small")
        remote.press(.right)
        remote.press(.select)
        XCTAssertTrue(app.buttons["Standard"].isSelected)
        remote.press(.down)
        if app.buttons["White"].hasFocus { remote.press(.left) }
        XCTAssertTrue(app.buttons["Color"].hasFocus)
        remote.press(.select)
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Customize"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
        remote.press(.select)
        XCTAssertTrue(app.buttons["Vertical"].waitForExistence(timeout: 5))
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Customize"].waitForExistence(timeout: 4))
        remote.press(.menu)
        XCTAssertTrue(app.buttons["Settings"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
        remote.press(.left)
        XCTAssertTrue(app.buttons["Sky View"].wait(for: \.hasFocus, toEqual: true, timeout: 4))
        for _ in 0..<4 { remote.press(.left) }
        XCTAssertTrue(app.buttons["Overview"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Network traffic"].waitForExistence(timeout: 4))
        capture("Traffic")
        remote.press(.up)
        XCTAssertTrue(app.buttons["15 min"].hasFocus)
        remote.press(.left)
        XCTAssertTrue(app.buttons["5 min"].hasFocus)
        capture("TimeRange")
        remote.press(.select)
        remote.press(.left)
        XCTAssertTrue(app.buttons["1 min"].hasFocus)
        remote.press(.select)
        remote.press(.down)
        XCTAssertTrue(app.buttons["Traffic"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Outage history"].waitForExistence(timeout: 4))
        capture("Outages")
        if app.buttons["Older"].exists {
            remote.press(.up)
            XCTAssertTrue(app.buttons["Older"].hasFocus)
            remote.press(.select)
            XCTAssertTrue(app.buttons["Newer"].isEnabled)
            capture("Older")
            if app.buttons["Older"].hasFocus { remote.press(.left) }
            XCTAssertTrue(app.buttons["Newer"].hasFocus)
            remote.press(.select)
            XCTAssertFalse(app.buttons["Newer"].isEnabled)
            remote.press(.down)
            XCTAssertTrue(app.buttons["Outages"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        }
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Dish health"].waitForExistence(timeout: 4))
        for name in ["Hardware", "Firmware", "GPS satellites", "Connected Starlink satellites"] {
            XCTAssertTrue(app.staticTexts[name].exists)
        }
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Average power")).firstMatch.exists
        )
        capture("Dish")
        remote.press(.right)
        XCTAssertTrue(app.staticTexts["Obstruction map"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Sky View"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        XCTAssertTrue(app.staticTexts["Estimated satellites"].exists)
        if app.buttons["Refresh orbits"].waitForExistence(timeout: 3) {
            capture("SkyView")
            remote.press(.up)
            XCTAssertTrue(app.buttons["Refresh orbits"].hasFocus)
            remote.press(.select)
            XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 4))
            remote.press(.menu)
            XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 4))
            capture("AfterCancel")
            if app.buttons["Refresh orbits"].hasFocus { remote.press(.down) }
            capture("AfterDown")
            XCTAssertTrue(app.buttons["Sky View"].wait(for: \.hasFocus, toEqual: true, timeout: 2))
        }
        remote.press(.left)
        XCTAssertTrue(app.buttons["Dish"].hasFocus)
    }
}
