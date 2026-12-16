import XCTest
import UIKit

final class WidgetSetupUITests: XCTestCase {
    @MainActor
    func testManualWidgetModeChooserOpens() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-no-app-group", "--ui-testing-reset"]
        app.launch()
        print("Reduce Motion in widget test: \(UIAccessibility.isReduceMotionEnabled)")
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        var visibleIcon: XCUIElement?
        for _ in 0..<4 {
            visibleIcon = home.icons.matching(identifier: "Moment").allElementsBoundByIndex.first {
                $0.frame.intersects(home.frame) && $0.isHittable
            }
            if visibleIcon != nil { break }
            home.swipeLeft()
        }
        let icon = try XCTUnwrap(visibleIcon, home.debugDescription)
        icon.press(forDuration: 1.3)
        let editHome = home.buttons["Edit Home Screen"]
        XCTAssertTrue(editHome.waitForExistence(timeout: 5), home.debugDescription)
        editHome.tap()

        let edit = home.buttons["Edit"]
        if edit.waitForExistence(timeout: 3) { edit.tap() }
        let addWidget = home.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "Add Widget")).firstMatch
        XCTAssertTrue(addWidget.waitForExistence(timeout: 5), home.debugDescription)
        addWidget.tap()

        // SpringBoard incorrectly reports the offscreen App Library field as
        // hittable. The gallery field has its own stable label.
        let search = home.searchFields["Search Widgets"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), home.debugDescription)
        search.tap()
        search.typeText("Moment")
        // A fresh simulator can present the system's QuickPath onboarding over
        // the results after the keyboard first appears.
        let keyboardTip = home.buttons["Continue"]
        if keyboardTip.waitForExistence(timeout: 3) { keyboardTip.tap() }
        let result = home.cells["Moment"]
        XCTAssertTrue(result.waitForExistence(timeout: 10), home.debugDescription)
        result.tap()
        let addSelected = home.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "Add Widget")).firstMatch
        XCTAssertTrue(addSelected.waitForExistence(timeout: 5), home.debugDescription)
        addSelected.tap()
        let done = home.buttons["Done"]
        if done.waitForExistence(timeout: 5) { done.tap() }

        let widget = home.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "Укажите дату и время", "Add a date and time")).firstMatch
        XCTAssertTrue(widget.waitForExistence(timeout: 15), home.debugDescription)
        widget.press(forDuration: 1.3)
        let editWidget = home.buttons.matching(
            NSPredicate(format: "label == %@ OR (label BEGINSWITH %@ AND label CONTAINS %@)",
                        "Edit Widget", "Edit", "Moment")
        ).firstMatch
        XCTAssertTrue(editWidget.waitForExistence(timeout: 5), home.debugDescription)
        editWidget.tap()

        let manualRows = home.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@ OR (label BEGINSWITH %@ AND label CONTAINS %@) OR (label BEGINSWITH %@ AND label CONTAINS %@)",
            ["Вручную", "Manual"], "Настройка", "Вручную", "Setup", "Manual"
        ))
        XCTAssertTrue(manualRows.firstMatch.waitForExistence(timeout: 5), home.debugDescription)
        let manual = try XCTUnwrap(manualRows.allElementsBoundByIndex.first(where: { $0.isHittable }), home.debugDescription)
        manual.tap()
        let fromApp = home.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Из приложения", "From the App")).firstMatch
        XCTAssertTrue(fromApp.waitForExistence(timeout: 5), "The mode chooser must actually open. " + home.debugDescription)
        let chooser = XCTAttachment(screenshot: home.screenshot())
        chooser.name = "Native widget mode chooser"
        chooser.lifetime = .keepAlways
        add(chooser)

        let choices = home.descendants(matching: .any).matching(NSPredicate(
            format: "(label BEGINSWITH %@ OR label BEGINSWITH %@) AND NOT label CONTAINS %@", "Вручную", "Manual", ":"
        ))
        let manualChoice = try XCTUnwrap(choices.allElementsBoundByIndex.first(where: { $0.isHittable }), home.debugDescription)
        manualChoice.tap()
        let date = home.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Дата и время", "Date and time")).firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 5), home.debugDescription)
        let fields = XCTAttachment(screenshot: home.screenshot())
        fields.name = "Native widget manual configuration"
        fields.lifetime = .keepAlways
        add(fields)

        // A small widget only exposes the currently visible configuration
        // rows. Scroll inside the edit card, away from the Home Screen pager.
        let style = home.buttons.matching(NSPredicate(
            format: "label IN %@ OR label CONTAINS %@ OR label CONTAINS %@",
            ["Classic", "Классика"], "Widget style: Classic", "Стиль виджета: Классика"
        )).firstMatch
        let up = home.switches.matching(NSPredicate(
            format: "label IN %@", ["Count up", "С момента"]
        )).firstMatch
        if !style.exists || !style.isHittable || !up.exists || !up.isHittable {
            let start = date.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -116)))
        }
        XCTAssertTrue(style.waitForExistence(timeout: 5), home.debugDescription)
        XCTAssertTrue(up.waitForExistence(timeout: 5), home.debugDescription)
        style.tap()
        let orbit = home.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Orbit", "Орбита"
        )).firstMatch
        XCTAssertTrue(orbit.waitForExistence(timeout: 5), home.debugDescription)
        let styles = XCTAttachment(screenshot: home.screenshot())
        styles.name = "Native widget style picker"
        styles.lifetime = .keepAlways
        add(styles)
        orbit.tap()
        XCTAssertTrue(date.waitForExistence(timeout: 5), home.debugDescription)
        let chosen = home.buttons.matching(NSPredicate(
            format: "label IN %@ OR label CONTAINS %@ OR label CONTAINS %@",
            ["Orbit", "Орбита"], "Widget style: Orbit", "Стиль виджета: Орбита"
        )).firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 5), home.debugDescription)
        let resultAfterSelection = XCTAttachment(screenshot: home.screenshot())
        resultAfterSelection.name = "Orbit selected in widget settings"
        resultAfterSelection.lifetime = .keepAlways
        add(resultAfterSelection)
    }
}
