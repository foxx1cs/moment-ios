import XCTest
import UIKit

final class PersonalizationUITests: XCTestCase {
    @MainActor
    private func launch(_ flags: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-no-app-group", "--ui-testing-reset", "-AppleLanguages", "(en)",
                               "-AppleLocale", "en_US"] + flags
        app.launch()
        return app
    }

    @MainActor
    private func keep(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        XCTAssertTrue(element.isEnabled, "Disabled \(element)", file: file, line: line)
        element.tap()
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication,
                        file: StaticString = #filePath, line: UInt = #line) {
        // Form rows are recycled. A full-screen flick can jump over the target
        // while the keyboard or a navigation transition is still settling.
        if element.waitForExistence(timeout: 2), element.isHittable { return }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.72))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.47))
        for _ in 0..<7 {
            if element.exists && element.isHittable { return }
            start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.25)
        }
        XCTAssertTrue(element.exists && element.isHittable, "Could not scroll to \(element)", file: file, line: line)
    }

    @MainActor
    private func waitForKeyboardDismissal(_ app: XCUIApplication) {
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                               object: app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 10), .completed)
    }

    @MainActor
    private func openMenuItem(_ identifier: String, title: String, in app: XCUIApplication) {
        tap(app.buttons["moreButton"])
        let item = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", identifier, title))
        tap(item.firstMatch)
    }

    @MainActor
    func testSuggestionFlipCinemaLandscapeAndSharePreview() {
        let app = launch()
        tap(app.buttons["createEventButton"])
        let field = app.textFields["eventTitleField"]
        tap(field)
        field.typeText("Trip in 2 hours")
        let guess = app.buttons["useSmartDate"]
        XCTAssertTrue(guess.waitForExistence(timeout: 5))
        keep(app, "Smart date confirmation")
        tap(guess)
        XCTAssertEqual(field.value as? String, "Trip")
        waitForKeyboardDismissal(app)
        let design = app.buttons["editAppearance"]
        reveal(design, in: app)
        tap(design)
        tap(app.buttons["clock-flip"])
        XCTAssertTrue(app.buttons["clock-flip"].isSelected)
        keep(app, "Appearance editor with flip timer")
        let sky = app.buttons["scene-aurora"]
        reveal(sky, in: app)
        tap(sky)
        XCTAssertTrue(sky.isSelected)
        keep(app, "Scene picker")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["saveEventButton"])
        let featured = app.buttons["featuredEvent"]
        XCTAssertTrue(featured.waitForExistence(timeout: 10))
        XCTAssertEqual(featured.label, "Trip")
        keep(app, "Aurora event with flip timer")
        tap(featured)
        tap(app.buttons["openFocus"])
        let cinema = app.buttons["cinematicMode"]
        tap(cinema)
        XCTAssertTrue(cinema.isSelected)
        keep(app, "Cinema portrait")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 10), .completed)
        XCTAssertTrue(app.buttons["closeFocus"].isHittable)
        keep(app, "Cinema landscape")
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.52))
        middle.tap()
        let controlsHidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                      object: app.buttons["closeFocus"])
        XCTAssertEqual(XCTWaiter.wait(for: [controlsHidden], timeout: 7), .completed)
        keep(app, "Cinema landscape without controls")
        middle.tap()
        XCTAssertTrue(app.buttons["closeFocus"].waitForExistence(timeout: 7))
        XCUIDevice.shared.orientation = .portrait
        tap(app.buttons["closeFocus"])
        tap(app.buttons["shareImage"])
        XCTAssertTrue(app.buttons["shareRenderedImage"].waitForExistence(timeout: 10))
        keep(app, "Preview of share card")
    }

    @MainActor
    func testCatalogOneTapAddThenTrashAndRestore() throws {
        let app = launch()
        tap(app.buttons["openCatalog"])
        let add = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'catalog-'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        keep(app, "Upcoming events catalog")
        let name = try XCTUnwrap(add.value as? String)
        tap(add)
        tap(app.buttons["closeCatalog"])
        let featured = app.buttons["featuredEvent"]
        XCTAssertTrue(featured.waitForExistence(timeout: 10))
        XCTAssertEqual(featured.label, name)
        tap(featured)
        let delete = app.buttons["deleteEvent"]
        reveal(delete, in: app)
        tap(delete)
        tap(app.buttons.matching(NSPredicate(format: "identifier == 'confirmDelete' OR label == 'Delete'")).firstMatch)
        XCTAssertTrue(app.buttons["createEventButton"].waitForExistence(timeout: 10))
        openMenuItem("openTrash", title: "Trash", in: app)
        XCTAssertTrue(app.buttons["restoreEvent"].waitForExistence(timeout: 10))
        keep(app, "Restore a deleted event")
        tap(app.buttons["restoreEvent"])
        tap(app.buttons["closeTrash"])
        XCTAssertTrue(featured.waitForExistence(timeout: 10))
        XCTAssertEqual(featured.label, name)
    }

    @MainActor
    func testElapsedEventAndAppearanceSettings() {
        let app = launch()
        tap(app.buttons["addEventButton"])
        let field = app.textFields["eventTitleField"]
        tap(field)
        field.typeText("Anniversary yesterday at 11:10:07")
        tap(app.buttons["useSmartDate"])
        XCTAssertEqual(field.value as? String, "Anniversary")
        XCTAssertEqual(app.buttons["editSeconds"].value as? String, "07")
        tap(app.buttons["saveEventButton"])
        let featured = app.buttons["featuredEvent"]
        XCTAssertTrue(featured.waitForExistence(timeout: 10))
        XCTAssertEqual(featured.label, "Anniversary")
        keep(app, "Time since anniversary")
        openMenuItem("openSettings", title: "Settings", in: app)
        let themes = app.segmentedControls["appearancePicker"]
        XCTAssertTrue(themes.waitForExistence(timeout: 10))
        tap(themes.buttons.element(boundBy: 2))
        XCTAssertTrue(themes.buttons.element(boundBy: 2).isSelected)
        for icon in ["AppIcon", "Midnight", "Dusk", "Aurora"] {
            XCTAssertTrue(app.buttons["icon-" + icon].exists)
        }
        keep(app, "Dark appearance and icon previews")
        tap(themes.buttons.element(boundBy: 1))
        XCTAssertTrue(themes.buttons.element(boundBy: 1).isSelected)
        keep(app, "Light appearance and icon previews")
        tap(themes.buttons.element(boundBy: 0))
        tap(app.buttons["closePreferences"])
        XCTAssertTrue(featured.waitForExistence(timeout: 10))
    }

    @MainActor
    func testAlternateIconCanBeSelectedAndRestored() {
        let app = launch()
        openMenuItem("openSettings", title: "Settings", in: app)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for icon in ["Dusk", "AppIcon"] {
            let item = app.buttons["icon-" + icon]
            tap(item)
            // The acknowledgement can belong to the application or SpringBoard.
            for owner in [app, system] {
                let alert = owner.alerts.firstMatch
                if alert.waitForExistence(timeout: 3) {
                    alert.buttons.firstMatch.tap()
                    break
                }
            }
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: item)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 8), .completed, "Icon " + icon)
        }
    }

    @MainActor
    func testCustomGroupAndCardSettingsSurviveRelaunch() {
        let app = launch()
        tap(app.buttons["createEventButton"])
        let title = app.textFields["eventTitleField"]
        tap(title)
        title.typeText("Weekend in 10 days")
        tap(app.buttons["useSmartDate"])
        XCTAssertEqual(title.value as? String, "Weekend")
        waitForKeyboardDismissal(app)
        let appearance = app.buttons["editAppearance"]
        reveal(appearance, in: app)
        tap(appearance)
        let serif = app.buttons["font-serif"]
        reveal(serif, in: app)
        tap(serif)
        XCTAssertTrue(serif.isSelected)
        let placement = app.switches["numbersFirst"]
        reveal(placement, in: app)
        placement.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(placement.value as? String, "1")
        let gradient = app.buttons["gradientEnd"]
        reveal(gradient, in: app)
        tap(gradient)
        tap(app.buttons["Rose"])
        keep(app, "Font position and gradient editor")
        tap(app.navigationBars.buttons.firstMatch)
        let group = app.buttons["eventGroup"]
        reveal(group, in: app)
        tap(group)
        tap(app.buttons["New group"])
        let name = app.textFields["groupName"]
        reveal(name, in: app)
        tap(name)
        name.typeText("Road trips")
        tap(app.buttons["saveEventButton"])
        XCTAssertTrue(app.buttons["featuredEvent"].waitForExistence(timeout: 10))
        app.terminate()
        app.launchArguments = ["--ui-testing-no-app-group", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.buttons["featuredEvent"].waitForExistence(timeout: 10))
        keep(app, "Personalized gradient and serif timer")
        tap(app.buttons["featuredEvent"])
        tap(app.buttons["editEvent"])
        reveal(group, in: app)
        XCTAssertTrue(group.label.contains("Road trips") || String(describing: group.value).contains("Road trips"))
        tap(appearance)
        reveal(serif, in: app)
        XCTAssertTrue(serif.isSelected)
        XCTAssertEqual(placement.value as? String, "1")
        XCTAssertTrue(gradient.label.contains("Rose") || String(describing: gradient.value).contains("Rose"))
    }

    @MainActor
    func testLiveWidgetStylePreviews() {
        let app = launch()
        let guide = app.buttons["openWidgetGuide"]
        reveal(guide, in: app)
        tap(guide)
        let styles = app.segmentedControls["widgetStylePreview"]
        XCTAssertTrue(styles.waitForExistence(timeout: 10))
        XCTAssertEqual(styles.buttons.count, 3)
        keep(app, "Classic widget in guide")
        for (index, name) in [(1, "Horizon"), (2, "Orbit")] {
            let item = styles.buttons.element(boundBy: index)
            tap(item)
            XCTAssertTrue(item.isSelected)
            keep(app, name + " widget in guide")
        }
    }

    @MainActor
    func testPrivateDataHiddenAfterColdLaunch() {
        let app = launch(["--ui-testing-locked"])
        XCTAssertTrue(app.buttons.matching(identifier: "privacyLock").firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["featuredEvent"].exists)
        XCTAssertFalse(app.debugDescription.contains("Hidden title"))
        XCTAssertFalse(app.debugDescription.contains("Sensitive note"))
        keep(app, "Private collection locked")
    }

    @MainActor
    func testRingCountdownReachesForegroundCelebration() {
        let app = launch(["--ui-testing-finish"])
        let featured = app.buttons["featuredEvent"]
        XCTAssertTrue(featured.waitForExistence(timeout: 10))
        XCTAssertEqual(featured.label, "Launch day")
        keep(app, "Ring countdown")
        let banner = app.descendants(matching: .any).matching(identifier: "celebrationBanner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 20))
        keep(app, "Foreground completion")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed)
    }
}
