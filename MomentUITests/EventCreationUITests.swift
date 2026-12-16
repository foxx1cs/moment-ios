import XCTest

final class EventCreationUITests: XCTestCase {
    @MainActor
    func testCreateEventAndRelaunchWithoutAppGroup() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-no-app-group", "--ui-testing-reset"]
        app.launch()

        XCTAssertFalse(app.alerts.firstMatch.exists, "Missing App Group must not show a blocking alert")
        let create = app.buttons["createEventButton"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        XCTAssertTrue(create.isEnabled)
        XCTAssertTrue(app.buttons["browseCatalog"].exists)
        attachScreenshot(app, name: "First launch")
        create.tap()

        let title = app.textFields["eventTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        attachScreenshot(app, name: "New event editor")
        for template in ["birthday", "travel", "game", "concert"] {
            XCTAssertTrue(app.buttons["template-" + template].isHittable)
        }
        let seconds = app.buttons["editSeconds"]
        seconds.tap()
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        wheel.adjust(toPickerWheelValue: "07")
        seconds.tap()
        title.tap()
        title.typeText("Flight to Tokyo")
        let save = app.buttons["saveEventButton"]
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let event = app.buttons["featuredEvent"]
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        XCTAssertEqual(event.label, "Flight to Tokyo")
        attachScreenshot(app, name: "Event saved without App Group")

        app.terminate()
        app.launchArguments = ["--ui-testing-no-app-group"]
        app.launch()
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        XCTAssertEqual(event.label, "Flight to Tokyo")
        let targetTime = event.value as? String ?? ""
        XCTAssertNotNil(targetTime.range(of: #":07([^0-9:]|$)"#, options: .regularExpression),
                        "The selected seconds must survive relaunch, got \(targetTime)")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        attachScreenshot(app, name: "Event persists after relaunch")

        event.tap()
        let focus = app.buttons["openFocus"]
        XCTAssertTrue(focus.waitForExistence(timeout: 10))
        attachScreenshot(app, name: "Event detail")
        focus.tap()
        let close = app.buttons["closeFocus"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        attachScreenshot(app, name: "Full screen countdown")
        close.tap()
        let closeDetails = app.buttons["closeDetails"]
        XCTAssertTrue(closeDetails.waitForExistence(timeout: 10))
        closeDetails.tap()

        // Check the second entry point (+) as well as the empty-state button.
        let add = app.buttons["addEventButton"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(add.isEnabled)
        add.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let birthday = app.buttons["template-birthday"]
        XCTAssertTrue(birthday.waitForExistence(timeout: 5))
        birthday.tap()
        XCTAssertTrue(birthday.isSelected)
        app.buttons["editSeconds"].tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        attachScreenshot(app, name: "Birthday and precision controls")
    }

    @MainActor
    func testRussianEditorAndCitySearch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-no-app-group", "--ui-testing-reset",
                               "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()
        let create = app.buttons["createEventButton"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        XCTAssertEqual(create.label, "Создать событие")
        create.tap()
        let zone = app.buttons["eventTimeZone"]
        XCTAssertTrue(zone.waitForExistence(timeout: 10))
        attachScreenshot(app, name: "Russian editor")
        zone.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("New York")
        let city = app.buttons["America/New_York"]
        XCTAssertTrue(city.waitForExistence(timeout: 10))
        city.tap()
        XCTAssertTrue(zone.waitForExistence(timeout: 10))
        XCTAssertTrue(zone.label.contains("New York") || String(describing: zone.value).contains("New York"))
        attachScreenshot(app, name: "Russian editor with New York date")
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
