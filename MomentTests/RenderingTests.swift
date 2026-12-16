import XCTest
import SwiftUI
import UIKit
@testable import Moment

final class RenderingTests: XCTestCase {
    @MainActor
    func testEveryLiveSceneDrawsDifferentFramesAndRespondsToTime() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let event = CountdownEvent(title: "Sunrise", date: start.addingTimeInterval(30 * 86_400), createdAt: start)
        let distant = event.intensity(at: start)
        let nearby = event.intensity(at: event.date.addingTimeInterval(-15))
        XCTAssertLessThan(distant, nearby)
        XCTAssertLessThanOrEqual(nearby, 1)
        for style in SceneStyle.allCases where style != .classic {
            let view = SceneBackdrop(scene: style, intensity: 0.9)
            let first = try XCTUnwrap(ImageRenderer(content: view.canvas(at: 4)
                .frame(width: 340, height: 245)).uiImage)
            let second = try XCTUnwrap(ImageRenderer(content: view.canvas(at: 6)
                .frame(width: 340, height: 245)).uiImage)
            let firstData = try XCTUnwrap(first.pngData())
            let secondData = try XCTUnwrap(second.pngData())
            XCTAssertGreaterThan(firstData.count, 1_500, style.rawValue)
            XCTAssertFalse(firstData == secondData, "Motion missing in \(style.rawValue)")
            keep(first, name: "Live scene - \(style.rawValue)")
        }
    }

    @MainActor
    func testAllClockStylesRenderFullSizeShareCards() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let settings: [(ClockStyle, SceneStyle, CardFont)] = [
            (.digital, .classic, .rounded), (.flip, .stars, .mono),
            (.ring, .sunset, .standard), (.minimal, .rain, .serif)
        ]
        for (clock, scene, font) in settings {
            let elapsed = clock == .ring
            let event = CountdownEvent(
                title: elapsed ? "Наше первое путешествие" : "Weekend in Barcelona",
                date: now.addingTimeInterval(elapsed ? -234_567 : 876_543),
                createdAt: now.addingTimeInterval(-987_654), symbol: "airplane",
                appearance: CardAppearance(clock: clock, scene: scene, typeface: font,
                                           endColor: .blue, numbersFirst: clock == .minimal),
                countsUp: elapsed)
            let image = try XCTUnwrap(EventImageShareSheet.render(event, at: now))
            XCTAssertEqual(image.cgImage?.width, 1080)
            XCTAssertEqual(image.cgImage?.height, 1920)
            keep(image, name: "Share card - \(clock.rawValue)")
        }
    }

    @MainActor
    func testPrivateSharingIsAlsoBlockedAtTheRenderer() {
        let event = CountdownEvent(title: "Sensitive event", date: .now, note: "Private", isPrivate: true)
        XCTAssertNil(EventImageShareSheet.render(event, at: .now))
        XCTAssertEqual(EventTextShare(event: event).message(at: .now), event.reminderTitle)
    }

    @MainActor
    func testAppBundleContainsTheAlternateIconsAndShortcutDefinitions() throws {
        let bundle = Bundle.main
        let icons = try XCTUnwrap(bundle.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        let alternates = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any])
        XCTAssertEqual(Set(alternates.keys), Set(MomentIcon.allCases.compactMap(\.identifier)))
        for icon in MomentIcon.allCases {
            XCTAssertNotNil(UIImage(named: icon.previewName), "Missing icon preview " + icon.previewName)
        }
        XCTAssertNotNil(bundle.object(forInfoDictionaryKey: "NSFaceIDUsageDescription"))
        let metadata = bundle.bundleURL.appendingPathComponent("Metadata.appintents/extract.actionsdata")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: metadata))
        let definitions = try XCTUnwrap(object as? [String: Any])
        let actions = try XCTUnwrap(definitions["actions"] as? [String: Any])
        for command in ["NextMomentIntent", "CreateMomentIntent", "MomentCatalogIntent"] {
            XCTAssertNotNil(actions[command], "Missing action " + command)
        }
        let phrases = try XCTUnwrap(definitions["autoShortcuts"] as? [Any])
        XCTAssertGreaterThanOrEqual(phrases.count, 3)
    }

    private func keep(_ image: UIImage, name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
