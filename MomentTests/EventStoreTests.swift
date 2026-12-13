import XCTest
@testable import Moment

final class EventStoreTests: XCTestCase {
    private func withStores(_ action: (SharedStore, SharedStore, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try action(SharedStore(fileURL: directory.appendingPathComponent("local.json")),
                   SharedStore(fileURL: directory.appendingPathComponent("shared.json")), directory)
    }

    @MainActor
    func testMissingAppGroupAllowsCreatingAndRestoringEvent() throws {
        try withStores { local, _, _ in
            let store = EventStore(localStoreProvider: { local },
                                   sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                                   reloadWidgets: {})
            XCTAssertTrue(store.isLoaded)
            XCTAssertNil(store.errorMessage)
            XCTAssertFalse(store.widgetsAvailable)
            let event = CountdownEvent(title: "Поездка", date: .now.addingTimeInterval(86400))
            XCTAssertTrue(store.save(event))

            let relaunched = EventStore(localStoreProvider: { local },
                                        sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                                        reloadWidgets: {})
            XCTAssertEqual(relaunched.events, [event])
            XCTAssertEqual(relaunched.archive.pinnedID, event.id)
            XCTAssertTrue(relaunched.isLoaded)
            XCTAssertNil(relaunched.errorMessage)
        }
    }

    @MainActor
    func testEditingAndDeletingWorkWithoutAppGroup() throws {
        try withStores { local, _, _ in
            let store = EventStore(localStoreProvider: { local },
                                   sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                                   reloadWidgets: {})
            var event = CountdownEvent(title: "Встреча", date: .now.addingTimeInterval(3600))
            XCTAssertTrue(store.save(event))
            event.title = "Новая встреча"
            XCTAssertTrue(store.save(event))
            XCTAssertEqual(try local.read().events, [event])
            XCTAssertTrue(store.delete(event))
            XCTAssertTrue(try local.read().events.isEmpty)
            XCTAssertNil(store.archive.pinnedID)
        }
    }

    @MainActor
    func testExistingSharedEventsAreMigratedOnceAndRetainedWithoutGroup() throws {
        try withStores { local, shared, _ in
            let event = CountdownEvent(title: "Из старой версии", date: .now.addingTimeInterval(3600))
            let original = EventArchive(events: [event], pinnedID: event.id)
            try shared.write(original)
            let migrated = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared }, reloadWidgets: {})
            XCTAssertEqual(migrated.archive, original)
            XCTAssertEqual(try local.read(), original)
            let withoutGroup = EventStore(localStoreProvider: { local },
                                          sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                                          reloadWidgets: {})
            XCTAssertEqual(withoutGroup.archive, original)
            XCTAssertTrue(withoutGroup.isLoaded)
        }
    }

    @MainActor
    func testVersion140ArchiveSurvivesUpgradeAndEditWithoutAppGroup() throws {
        try withStores { local, _, directory in
            // Intentionally encoded as it was in 1.4.0, without new optional fields.
            let fixture = Data("""
            {
              "events": [{
                "id":"60370BE9-A628-49D6-B933-991E2B5155E8",
                "title":"День рождения", "date":841053607, "createdAt":802400000.25,
                "theme":"rose", "symbol":"gift", "note":"Торт",
                "category":"celebration", "photoData":"AQID", "reminderOffsets":[86400,0],
                "repeatsAnnually":true, "repeatMonth":8, "repeatDay":27, "repeatSecondsOfDay":36007
              }],
              "pinnedID":"60370BE9-A628-49D6-B933-991E2B5155E8"
            }
            """.utf8)
            let file = directory.appendingPathComponent("local.json")
            try fixture.write(to: file)
            let store = EventStore(localStoreProvider: { local },
                                   sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                                   reloadWidgets: {})
            XCTAssertTrue(store.isLoaded)
            XCTAssertEqual(try Data(contentsOf: file), fixture)
            var event = try XCTUnwrap(store.events.first)
            XCTAssertEqual(store.archive.pinnedID, event.id)
            XCTAssertEqual(event.date, Date(timeIntervalSinceReferenceDate: 841_053_607))
            XCTAssertEqual(event.createdAt, Date(timeIntervalSinceReferenceDate: 802_400_000.25))
            XCTAssertEqual(event.repeatSecondsOfDay, 36_007)
            XCTAssertEqual(event.note, "Торт")
            XCTAssertEqual(event.photoData, Data([1, 2, 3]))
            XCTAssertEqual(event.reminderOffsets, [86_400, 0])
            XCTAssertNil(event.timeZoneID)
            XCTAssertNil(event.repeatStartYear)
            event.title = "Праздник"
            // The test host must never register a real notification.
            event.reminderOffsets = []
            XCTAssertTrue(store.save(event))
            XCTAssertEqual(try local.read(), EventArchive(events: [event], pinnedID: event.id))
        }
    }

    @MainActor
    func testLocalDataWinsOverOldWidgetCopy() throws {
        try withStores { local, shared, _ in
            let event = CountdownEvent(title: "Локальное событие", date: .now.addingTimeInterval(3600))
            let archive = EventArchive(events: [event], pinnedID: event.id)
            try local.write(archive)
            try shared.write(EventArchive())
            let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared }, reloadWidgets: {})
            XCTAssertEqual(store.archive, archive)
            XCTAssertEqual(try shared.read(), archive)
            XCTAssertTrue(store.widgetsAvailable)
        }
    }

    @MainActor
    func testTimeChangeRefreshesWidgetWithoutEditingEvent() throws {
        try withStores { local, shared, _ in
            var reloads = 0
            let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared },
                                   reloadWidgets: { reloads += 1 })
            let event = CountdownEvent(title: "Birthday", date: .now.addingTimeInterval(3600),
                                       repeatsAnnually: true)
            XCTAssertTrue(store.save(event))
            let before = reloads
            store.reload()
            XCTAssertEqual(reloads, before)
            store.reload(timeChanged: true)
            XCTAssertEqual(reloads, before + 1)
            XCTAssertEqual(try shared.read().events, [event])
        }
    }

    @MainActor
    func testWidgetWriteFailureDoesNotFailLocalSave() throws {
        try withStores { local, _, directory in
            try local.write(EventArchive())
            let unwritable = SharedStore(fileURL: directory.appendingPathComponent("missing/shared.json"))
            let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { unwritable }, reloadWidgets: {})
            let event = CountdownEvent(title: "Сохранено локально", date: .now.addingTimeInterval(3600))
            XCTAssertTrue(store.save(event))
            XCTAssertEqual(try local.read().events, [event])
            XCTAssertTrue(store.isLoaded)
            XCTAssertNil(store.errorMessage)
            XCTAssertFalse(store.widgetsAvailable)
        }
    }

    @MainActor
    func testLocalWriteFailureDoesNotClaimSuccessOrChangeWidget() throws {
        try withStores { local, shared, directory in
            try local.write(EventArchive())
            var available = true
            let missing = SharedStore(fileURL: directory.appendingPathComponent("missing/local.json"))
            let store = EventStore(localStoreProvider: { available ? local : missing },
                                   sharedStoreProvider: { shared }, reloadWidgets: {})
            let before = try shared.read()
            available = false
            let event = CountdownEvent(title: "Не сохранено", date: .now.addingTimeInterval(3600))
            XCTAssertFalse(store.save(event))
            XCTAssertTrue(store.events.isEmpty)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertEqual(try shared.read(), before)
        }
    }

    @MainActor
    func testCorruptLocalFileIsNotOverwritten() throws {
        try withStores { local, shared, directory in
            let file = directory.appendingPathComponent("local.json")
            let broken = Data("broken archive".utf8)
            try broken.write(to: file)
            let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared }, reloadWidgets: {})
            XCTAssertFalse(store.isLoaded)
            XCTAssertNotNil(store.errorMessage)
            XCTAssertFalse(store.save(CountdownEvent(title: "Тест", date: .now)))
            XCTAssertEqual(try Data(contentsOf: file), broken)
            XCTAssertFalse(shared.hasArchive)
        }
    }

    @MainActor
    func testUnpinSurvivesEditsAndWidgetGetsOnlyDisplayData() throws {
        try withStores { local, shared, _ in
            let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared }, reloadWidgets: {})
            let event = CountdownEvent(title: "Trip", date: .now.addingTimeInterval(86400),
                                       note: "Private", photoData: Data([42]))
            XCTAssertTrue(store.save(event))
            store.togglePin(event)
            try store.prepareSync()
            var updated = event
            updated.title = "New title"
            XCTAssertTrue(store.save(updated))
            let copy = try shared.read()
            XCTAssertNil(copy.pinnedID)
            XCTAssertNil(copy.events.first?.photoData)
            XCTAssertEqual(copy.events.first?.note, "")
            XCTAssertNil(copy.syncHistory)
            XCTAssertNotNil(try local.read().syncHistory)
            XCTAssertEqual(try local.read().events, [updated])
            XCTAssertTrue(store.delete(updated))
            XCTAssertTrue(try XCTUnwrap(local.read().syncHistory?[event.id.uuidString]).deleted)
        }
    }
}
