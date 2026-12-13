import XCTest
@testable import Moment

final class SyncSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_850_000_000)

    func testIndependentChangesConvergeAndDeletedItemsStayDeleted() throws {
        let one = CountdownEvent(title: "One", date: now, photoData: Data([42]))
        let two = CountdownEvent(title: "Two", date: now)
        var a = EventArchive(events: [one, two], pinnedID: one.id)
        a.startHistory()
        var b = a
        a.events[0].note = "Changed offline"
        a.recordChange(id: one.id)
        b.events.removeLast()
        b.recordChange(id: two.id, deleted: true)
        b.pinnedID = two.id
        var left = try SyncSnapshot(archive: a)
        var right = try SyncSnapshot(archive: b)
        let stale = left
        try left.merge(right)
        try right.merge(stale)
        XCTAssertEqual(left, right)
        let merged = left.applying(to: b)
        XCTAssertEqual(merged.events, [a.events[0]])
        XCTAssertNil(merged.pinnedID)
        XCTAssertEqual(left.applying(to: a).pinnedID, one.id)
        try left.merge(stale)
        XCTAssertEqual(left, right)
    }

    func testFolderRoundTripOfflineEditsRestoreAndDamagedFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let firstID = UUID()
        let secondID = UUID()
        let event = CountdownEvent(title: "Departure", date: now, note: "Gate 12",
                                   reminderOffsets: [60], repeatsAnnually: true,
                                   timeZoneID: "America/New_York", photoData: Data([2, 7, 10]))
        var first = EventArchive(events: [event])
        var second = EventArchive()
        first.startHistory()
        second.startHistory()
        first = try SyncFolder.exchange(first, in: folder, writerID: firstID)
        second = try SyncFolder.exchange(second, in: folder, writerID: secondID)
        XCTAssertEqual(second.events, [event])
        first.events[0].title = "First edit"
        first.recordChange(id: event.id, at: now)
        second.events[0].title = "Later edit"
        second.recordChange(id: event.id, at: now.addingTimeInterval(1))
        second = try SyncFolder.exchange(second, in: folder, writerID: secondID)
        first = try SyncFolder.exchange(first, in: folder, writerID: firstID)
        XCTAssertEqual(first.events.first?.title, "Later edit")
        second.events.removeAll()
        second.recordChange(id: event.id, deleted: true, at: now.addingTimeInterval(2))
        second = try SyncFolder.exchange(second, in: folder, writerID: secondID)
        first = try SyncFolder.exchange(first, in: folder, writerID: firstID)
        XCTAssertTrue(first.events.isEmpty)
        first.events.append(event)
        first.recordChange(id: event.id, at: now.addingTimeInterval(-10))
        first = try SyncFolder.exchange(first, in: folder, writerID: firstID)
        second = try SyncFolder.exchange(second, in: folder, writerID: secondID)
        XCTAssertEqual(second.events, [event])
        let badFile = folder.appendingPathComponent("Moment-\(firstID.uuidString).json")
        let damaged = Data("bad data".utf8)
        try damaged.write(to: badFile)
        XCTAssertThrowsError(try SyncFolder.exchange(first, in: folder, writerID: firstID))
        XCTAssertEqual(try Data(contentsOf: badFile), damaged)
    }

    func testExportStripsHistoryAndSupportsLegacyBackup() throws {
        var archive = EventArchive(events: [CountdownEvent(title: "Event", date: now)])
        archive.startHistory()
        archive.recordChange(id: UUID(), deleted: true)
        let exported = EventBackupDocument(archive: archive).archive
        XCTAssertNil(exported.syncHistory)
        XCTAssertEqual(try EventBackupDocument.decode(JSONEncoder().encode(exported)), exported)
        let isoEncoder = JSONEncoder()
        isoEncoder.dateEncodingStrategy = .iso8601
        let backup = try isoEncoder.encode(exported)
        XCTAssertEqual(try EventBackupDocument.decode(backup).events.first?.date, now)
    }

    func testSavedFolderBookmarkResolvesAfterRelaunch() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try JSONEncoder().encode(SyncFolder(url: folder))
        let restored = try JSONDecoder().decode(SyncFolder.self, from: settings)
        var first = EventArchive(events: [CountdownEvent(title: "Trip", date: now)])
        first.startHistory()
        let written = try await restored.exchange(first)
        XCTAssertEqual(written, first)
        var other = EventArchive()
        other.startHistory()
        let read = try await SyncFolder(url: folder).exchange(other)
        XCTAssertEqual(read.events, first.events)
    }
}
