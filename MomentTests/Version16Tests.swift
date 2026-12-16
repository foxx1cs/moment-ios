import XCTest
import UserNotifications
@testable import Moment

final class Version16Tests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0,
                      _ minute: Int = 0, _ second: Int = 0) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day,
                                      hour: hour, minute: minute, second: second))!
    }

    func testPreviousArchiveUsesSafeDefaultsAndKeepsFormattingOnRoundTrip() throws {
        let data = Data(#"{"events":[{"id":"D12419BA-6A06-49AA-A7A6-CDFF8A798D4D","title":"Concert","date":812345600,"createdAt":800000000,"theme":"peach","note":"Balcony","category":"celebration","reminderOffsets":[0]}],"pinnedID":"D12419BA-6A06-49AA-A7A6-CDFF8A798D4D"}"#.utf8)
        var archive = try JSONDecoder().decode(EventArchive.self, from: data)
        let event = try XCTUnwrap(archive.events.first)
        XCTAssertEqual(event.appearance, CardAppearance())
        XCTAssertFalse(event.isPrivate || event.countsUp)
        XCTAssertEqual(archive.pinnedID, event.id)
        XCTAssertEqual(event.note, "Balcony")
        XCTAssertNil(archive.trash)
        archive.events[0].appearance = CardAppearance(clock: .flip, scene: .sunset, typeface: .mono,
                                                     endColor: .rose, blur: 13, numbersFirst: true)
        archive.events[0].countsUp = true
        archive.events[0].category = "custom:Trips"
        let restored = try EventBackupDocument.decode(JSONEncoder().encode(archive))
        XCTAssertEqual(restored, archive)
        XCTAssertEqual(EventGroup.name(restored.events[0].category), "Trips")
        XCTAssertEqual(EventGroup.available(in: restored.events + restored.events).filter { $0 == "custom:Trips" }.count, 1)
        let groups = EventGroup.available(in: restored.events)
        XCTAssertNil(EventGroup.resolve("  ", among: groups))
        XCTAssertEqual(EventGroup.resolve(" trips ", among: groups), "custom:Trips")
        XCTAssertEqual(EventGroup.resolve("  Hiking  ", among: groups), "custom:Hiking")
        XCTAssertEqual(EventGroup.resolve(String(repeating: "a", count: 40), among: groups),
                       "custom:" + String(repeating: "a", count: 28))
        XCTAssertEqual(CardAppearance(blur: 90).blurRadius, 24)
        XCTAssertEqual(CardAppearance(blur: -2).blurRadius, 0)
    }

    func testSuggestionsUnderstandBothLanguagesAndPreserveSeconds() {
        let now = date(2026, 12, 31, 12, 25, 16)
        let cases: [(String, String, Date)] = [
            ("Отпуск 15 августа в 18:30", "Отпуск", date(2027, 8, 15, 18, 30)),
            ("Концерт 15.08.2027 в 18:30:07", "Концерт", date(2027, 8, 15, 18, 30, 7)),
            ("🎮 Релиз послезавтра в 10", "🎮 Релиз", date(2027, 1, 2, 10)),
            ("Поезд через 3 минуты", "Поезд", now.addingTimeInterval(180)),
            ("Звонок через 1 час", "Звонок", now.addingTimeInterval(3600)),
            ("Coffee in 12 seconds", "Coffee", now.addingTimeInterval(12)),
            ("Flight tomorrow at 12:05 am", "Flight", date(2027, 1, 1, 0, 5)),
            ("Launch on March 5th, 2027 at 6:45:19 PM", "Launch", date(2027, 3, 5, 18, 45, 19)),
            ("New Year 2027-01-01 00:00", "New Year", date(2027, 1, 1)),
            ("Leap day 29 February", "Leap day", date(2028, 2, 29))
        ]
        for (text, title, expectedDate) in cases {
            XCTAssertEqual(SmartDate.parse(text, now: now, calendar: utc),
                           SmartDate(title: title, date: expectedDate), text)
        }
        XCTAssertEqual(SmartDate.parse("Мы вместе 15 августа", now: now, calendar: utc, past: true)?.date,
                       date(2026, 8, 15))
    }

    func testSuggestionsRespectLocalTimeAndRejectInvalidInput() {
        for text in ["сегодня", "15 августа", "Вылет 31 апреля", "Day 29.02.2027",
                     "X 2027-21-99", "Рейс завтра 24:61", "Show in 0 days", "X tomorrow at 13 pm",
                     "X 2027-03-04 10:30:60", "Birthday", "Meet in April"] {
            XCTAssertNil(SmartDate.parse(text, calendar: utc), text)
        }
        var ny = utc
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        XCTAssertEqual(SmartDate.parse("Taxi tomorrow at 8 am", now: date(2027, 1, 2, 3), calendar: ny)?.date,
                       date(2027, 1, 2, 13))
        XCTAssertNil(SmartDate.parse("Flight 2027-03-14 02:15", calendar: ny))
    }

    func testElapsedClockUsesAbsoluteTimeAndNeverSchedulesDeadlines() {
        let start = date(2026, 1, 1)
        let event = CountdownEvent(title: "Since", date: start, reminderOffsets: [0, 60], countsUp: true)
        XCTAssertEqual(event.displayTime(at: start.addingTimeInterval(-12)).totalSeconds, 0)
        XCTAssertEqual(event.displayTime(at: start.addingTimeInterval(0.99)).totalSeconds, 0)
        XCTAssertEqual(event.displayTime(at: start.addingTimeInterval(1.0)).totalSeconds, 1)
        let resumed = start.addingTimeInterval(2 * 86_400 + 43_200)
        XCTAssertEqual(event.displayTime(at: resumed).days, 2)
        XCTAssertEqual(event.displayTime(at: resumed).hours, 12)
        XCTAssertEqual(event.progress(at: resumed), 0.5, accuracy: 1e-8)
        XCTAssertFalse(event.canStartLiveActivity)
        XCTAssertTrue(ReminderPlan.make(events: [event], now: start.addingTimeInterval(-1_000)).isEmpty)
        let future = CountdownEvent(title: "Tomorrow", date: resumed.addingTimeInterval(120))
        var archive = EventArchive(events: [event, future], pinnedID: event.id)
        XCTAssertEqual(archive.featured(at: resumed), event)
        archive.pinnedID = nil
        XCTAssertEqual(archive.featured(at: resumed), future)
        XCTAssertEqual(archive.featured(at: future.date), event)
    }

    func testManualWidgetCanCountUpFromAnExactSecond() throws {
        let start = date(2026, 5, 8, 9, 3, 5)
        let event = try XCTUnwrap(ManualWidgetEvent.make(title: "Trip", date: start, seconds: 17,
                                                        countsUp: true, calendar: utc))
        XCTAssertTrue(event.countsUp)
        XCTAssertEqual(event.date, date(2026, 5, 8, 9, 3, 17))
        XCTAssertEqual(event.displayTime(at: start.addingTimeInterval(13)).totalSeconds, 1)
    }

    func testPrivateDetailsNeverReachExportsSiriOrWidgets() throws {
        let now = date(2026, 12, 1)
        let hidden = CountdownEvent(title: "Private-name", date: now.addingTimeInterval(15),
                                    note: "Private-note", reminderOffsets: [0], isPrivate: true)
        let open = CountdownEvent(title: "Conference", date: now.addingTimeInterval(100),
                                  note: "Room 1", photoData: Data([2]))
        let elapsed = CountdownEvent(title: "Since", date: now.addingTimeInterval(-5), countsUp: true)
        var archive = EventArchive(events: [hidden, open, elapsed], pinnedID: hidden.id)
        archive.moveToTrash(CountdownEvent(title: "Trash-name", date: now), now: now)
        archive.startHistory()
        let widgets = archive.widgetArchive
        let backup = EventBackupDocument(archive: archive).archive
        XCTAssertNil(widgets.pinnedID)
        XCTAssertNil(backup.pinnedID)
        XCTAssertNil(widgets.trash)
        XCTAssertNil(backup.trash)
        XCTAssertEqual(backup.events, [open, elapsed])
        XCTAssertEqual(widgets.events.map(\.title), [open.title, elapsed.title])
        XCTAssertNil(widgets.events.first?.photoData)
        XCTAssertEqual(widgets.events.first?.note, "")
        XCTAssertNotEqual(hidden.reminderTitle, hidden.title)
        XCTAssertFalse(hidden.canStartLiveActivity)
        XCTAssertEqual(NextMomentIntent.next(in: archive, at: now), open)
        XCTAssertNil(NextMomentIntent.next(in: archive, at: open.date))
        let encoded = try JSONEncoder().encode(SyncSnapshot(archive: archive))
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("Private-") || text.contains("Trash-name") || text.contains(hidden.id.uuidString))
    }

    func testPrivateLocalChangeWinsAgainstNewerPublicCopyOnPeer() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = UUID(), second = UUID()
        let original = CountdownEvent(title: "Original", date: .now)
        var local = EventArchive(events: [original])
        local.startHistory()
        var peer = local
        local.events[0].isPrivate = true
        local.events[0].title = "Keep secret"
        local.recordChange(id: original.id, deleted: true)
        peer.events[0].title = "Old public copy"
        peer.recordChange(id: original.id, at: .now.addingTimeInterval(200))
        peer = try SyncFolder.exchange(peer, in: folder, writerID: second)
        let merged = try SyncFolder.exchange(local, in: folder, writerID: first)
        XCTAssertEqual(merged.events, local.events)
        XCTAssertTrue(try XCTUnwrap(merged.syncHistory?[original.id.uuidString]).deleted)
        XCTAssertNoThrow(try SyncSnapshot(archive: merged))
        peer = try SyncFolder.exchange(peer, in: folder, writerID: second)
        XCTAssertTrue(peer.events.isEmpty)
        XCTAssertEqual(peer.trash?.first?.event.title, "Old public copy")
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("Keep secret"))
        }
        XCTAssertEqual(try SyncFolder.exchange(merged, in: folder, writerID: first), merged)
    }

    func testTrashExpiresAtExactlyThirtyDaysAndCannotResurrectLiveItems() {
        let now = date(2026, 12, 1)
        let event = CountdownEvent(title: "Trip", date: now)
        var archive = EventArchive()
        archive.moveToTrash(event, now: now)
        archive.moveToTrash(event, now: now)
        XCTAssertEqual(archive.trash?.count, 1)
        archive.cleanTrash(at: now.addingTimeInterval(30 * 86_400 - 1))
        XCTAssertEqual(archive.trash?.first?.event, event)
        archive.cleanTrash(at: now.addingTimeInterval(30 * 86_400))
        XCTAssertNil(archive.trash)
        archive.moveToTrash(event, now: now)
        archive.events = [event]
        archive.cleanTrash(at: now)
        XCTAssertNil(archive.trash)
    }

    @MainActor
    func testLockedStoreRejectsOverwritesAndProtectsPrivateTrash() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let local = SharedStore(fileURL: directory.appendingPathComponent("local.json"))
        let shared = SharedStore(fileURL: directory.appendingPathComponent("shared.json"))
        let event = CountdownEvent(title: "Hidden", date: .now, isPrivate: true)
        let old = CountdownEvent(title: "Hidden in trash", date: .now, isPrivate: true)
        var archive = EventArchive(events: [event], pinnedID: event.id)
        archive.moveToTrash(old, now: .now)
        try local.write(archive)
        let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared }, reloadWidgets: {})
        XCTAssertTrue(store.hasPrivateEvents)
        XCTAssertTrue(store.events.isEmpty && store.deletedEvents.isEmpty)
        XCTAssertFalse(store.delete(event))
        XCTAssertFalse(store.restore(old.id))
        XCTAssertFalse(store.erase(old.id))
        var changed = event
        changed.isPrivate = false
        XCTAssertFalse(store.save(changed))
        changed.id = old.id
        XCTAssertFalse(store.save(changed))
        XCTAssertEqual(store.mergeImported(EventArchive(events: [changed])), 0)
        XCTAssertEqual(try local.read(), archive)
        XCTAssertTrue(try shared.read().events.isEmpty)
    }

    @MainActor
    func testTrashSurvivesRelaunchAndSupportsRestoreAndPermanentRemoval() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let local = SharedStore(fileURL: file)
        func launch() -> EventStore {
            EventStore(localStoreProvider: { local },
                       sharedStoreProvider: { throw SharedStoreError.unavailableGroup }, reloadWidgets: {})
        }
        let store = launch()
        let event = CountdownEvent(title: "Work", date: .now.addingTimeInterval(500),
                                   note: "Note", photoData: Data([4, 5]))
        XCTAssertTrue(store.save(event))
        try store.prepareSync()
        XCTAssertTrue(store.delete(event))
        XCTAssertTrue(try XCTUnwrap(store.archive.syncHistory?[event.id.uuidString]).deleted)
        let relaunched = launch()
        XCTAssertEqual(relaunched.deletedEvents.first?.event, event)
        XCTAssertTrue(relaunched.restore(event.id))
        XCTAssertFalse(try XCTUnwrap(relaunched.archive.syncHistory?[event.id.uuidString]).deleted)
        XCTAssertTrue(relaunched.deletedEvents.isEmpty)
        XCTAssertEqual(try local.read().events, [event])
        XCTAssertTrue(relaunched.delete(event))
        XCTAssertTrue(relaunched.erase(event.id))
        XCTAssertFalse(launch().restore(event.id))
        XCTAssertNil(try local.read().trash)
    }

    func testCatalogUsesLocalMidnightUniqueIDsAndRollsHolidaysForward() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let now = date(2026, 12, 1)
        let entries = CatalogEntry.upcoming(at: now, zone: zone)
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
        XCTAssertEqual(entries.count, 15)
        XCTAssertTrue(entries.allSatisfy { $0.date > now && ($0.kind == .celebration || $0.source?.scheme == "https") })
        XCTAssertEqual(entries.map(\.date), entries.map(\.date).sorted())
        let newYear = try XCTUnwrap(entries.first { $0.id == "new-year-2027" })
        XCTAssertEqual(newYear.date, date(2026, 12, 31, 15))
        XCTAssertEqual(newYear.event().catalogID, newYear.id)
        let later = CatalogEntry.upcoming(at: date(2028, 1, 1), zone: zone)
        XCTAssertEqual(later.count, 6)
        XCTAssertTrue(later.allSatisfy { $0.kind == .celebration })
        XCTAssertTrue(later.contains { $0.id == "new-year-2029" })
    }

    @MainActor
    func testShortcutSavesPreciseDatesAndRejectsBadRequests() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let local = SharedStore(fileURL: file)
        let store = EventStore(localStoreProvider: { local },
                               sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                               reloadWidgets: {})
        let now = date(2026, 12, 31, 23, 58, 20)
        let due = date(2027, 1, 1, 0, 0, 7)
        for name in [" ", String(repeating: "m", count: 61)] {
            XCTAssertThrowsError(try CreateMomentIntent.create(title: name, date: due, store: store, now: now))
        }
        XCTAssertThrowsError(try CreateMomentIntent.create(title: "Now", date: now, store: store, now: now))
        XCTAssertTrue(store.events.isEmpty)
        let created = try CreateMomentIntent.create(title: "  New Year  ", date: due, store: store, now: now)
        XCTAssertEqual(created.title, "New Year")
        XCTAssertEqual(created.date, due)
        XCTAssertEqual(try local.read().events, [created])
        XCTAssertEqual(NextMomentIntent.next(in: try local.read(), at: now), created)
        XCTAssertEqual(created.remaining(at: now).totalSeconds, 107)
    }

    @MainActor
    func testProtectedEventRequiresAuthenticationAndRelocksItsTrash() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let local = SharedStore(fileURL: directory.appendingPathComponent("local.json"))
        let shared = SharedStore(fileURL: directory.appendingPathComponent("shared.json"))
        var passes = false
        let store = EventStore(localStoreProvider: { local }, sharedStoreProvider: { shared },
                               authenticate: { _, _ in passes }, reloadWidgets: {})
        var event = CountdownEvent(title: "Private", date: .now.addingTimeInterval(60))
        XCTAssertTrue(store.save(event))
        try store.prepareSync()
        XCTAssertEqual(try shared.read().events.first?.title, event.title)
        event.isPrivate = true
        do {
            try await store.unlock()
            XCTFail("Denied authentication must keep the store locked")
        } catch { XCTAssertFalse(store.hasPrivateAccess) }
        XCTAssertFalse(store.save(event))
        passes = true
        try await store.unlock()
        XCTAssertTrue(store.save(event))
        XCTAssertTrue(try shared.read().events.isEmpty)
        XCTAssertTrue(try XCTUnwrap(store.archive.syncHistory?[event.id.uuidString]).deleted)
        XCTAssertEqual(store.events, [event])
        let session = store.sessionID
        store.lock()
        XCTAssertNotEqual(store.sessionID, session)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertFalse(store.delete(event))
        try await store.unlock()
        XCTAssertTrue(store.delete(event))
        XCTAssertEqual(store.deletedEvents.first?.event, event)
        store.lock()
        XCTAssertTrue(store.deletedEvents.isEmpty)
        XCTAssertFalse(store.restore(event.id))
        try await store.unlock()
        XCTAssertTrue(store.restore(event.id))
        XCTAssertEqual(store.events, [event])
        XCTAssertTrue(try shared.read().events.isEmpty)
        XCTAssertNoThrow(try SyncSnapshot(archive: store.archive))
    }

    @MainActor
    func testLateAuthenticationResultCannotUnlockANewSession() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let local = SharedStore(fileURL: file)
        var suspend: (() -> Void)?
        let store = EventStore(localStoreProvider: { local },
                               sharedStoreProvider: { throw SharedStoreError.unavailableGroup },
                               authenticate: { _, _ in
                                   suspend?()
                                   return true
                               }, reloadWidgets: {})
        suspend = { [weak store] in store?.lock() }
        do {
            try await store.unlock()
            XCTFail("The result of a cancelled authentication was accepted")
        } catch is CancellationError {}
        XCTAssertFalse(store.hasPrivateAccess)
    }

    func testPreviouslyScheduledPublicTitlesArePurgedOnProtection() {
        let id = UUID().uuidString
        let identifier = ReminderScheduler.identifierPrefix + id + ".0.1800000000"
        let content = UNMutableNotificationContent()
        content.title = "Old name"
        let older = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        XCTAssertEqual(ReminderScheduler.stalePrivateTitle(older, protected: [id]), identifier)
        XCTAssertNil(ReminderScheduler.stalePrivateTitle(older, protected: [UUID().uuidString]))
        content.userInfo = ["eventID": id]
        let current = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        XCTAssertEqual(ReminderScheduler.stalePrivateTitle(current, protected: [id]), identifier)
        content.title = String(localized: "Личное событие")
        let safe = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        XCTAssertNil(ReminderScheduler.stalePrivateTitle(safe, protected: [id]))
    }
}
