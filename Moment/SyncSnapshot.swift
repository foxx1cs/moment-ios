import Foundation

extension EventArchive {
    mutating func startHistory() {
        guard syncHistory == nil else { return }
        syncHistory = [:]
        for event in events {
            recordChange(id: event.id, at: event.createdAt)
        }
    }

    mutating func recordChange(id: UUID, deleted: Bool = false, at now: Date = .now) {
        guard syncHistory != nil else { return }
        let key = id.uuidString
        // An edit following a merge must outrank the revision it was made from,
        // even if the two devices have slightly different clocks.
        let previous = syncHistory?[key]?.timestamp ?? .distantPast
        syncHistory?[key] = EventRevision(timestamp: max(now, previous.addingTimeInterval(0.001)),
                                         changeID: UUID(), deleted: deleted)
    }
}

/// Each installation writes just its own file. An offline device therefore
/// cannot replace another device's newer archive with a stale snapshot.
struct SyncSnapshot: Codable, Equatable, Sendable {
    struct Record: Codable, Equatable, Sendable {
        let revision: EventRevision
        let event: CountdownEvent?
    }

    let version: Int
    private(set) var records: [String: Record]

    init(archive: EventArchive) throws {
        version = 1
        guard let history = archive.syncHistory else { throw SyncError.invalidSnapshot }
        let events = Dictionary(archive.events.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        guard events.count == archive.events.count, events.keys.allSatisfy({ history[$0] != nil }) else {
            throw SyncError.invalidSnapshot
        }
        records = history.mapValues { Record(revision: $0, event: nil) }
        for (key, event) in events {
            guard let revision = history[key] else { throw SyncError.invalidSnapshot }
            records[key] = Record(revision: revision, event: event)
        }
        try validate()
    }

    private func validate() throws {
        guard version == 1 else { throw SyncError.unsupportedVersion }
        for (key, record) in records {
            guard UUID(uuidString: key)?.uuidString == key,
                  record.revision.deleted == (record.event == nil),
                  record.event == nil || record.event?.id.uuidString == key else {
                throw SyncError.invalidSnapshot
            }
        }
    }

    mutating func merge(_ other: SyncSnapshot) throws {
        try other.validate()
        for (key, incoming) in other.records {
            if let existing = records[key] {
                if existing.revision == incoming.revision && existing != incoming {
                    throw SyncError.invalidSnapshot
                }
                if existing.revision >= incoming.revision { continue }
            }
            records[key] = incoming
        }
    }

    func applying(to archive: EventArchive) -> EventArchive {
        var result = archive
        let existingIDs = Set(archive.events.map { $0.id.uuidString })
        result.events = archive.events.compactMap { records[$0.id.uuidString]?.event }
        let additions = records.keys.filter { !existingIDs.contains($0) }.sorted()
        result.events.append(contentsOf: additions.compactMap { records[$0]?.event })
        result.syncHistory = records.mapValues(\.revision)
        if let pin = archive.pinnedID, records[pin.uuidString]?.event == nil { result.pinnedID = nil }
        return result
    }
}

enum SyncError: LocalizedError {
    case invalidSnapshot
    case unsupportedVersion
    case folderUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidSnapshot:
            return String(localized: "Не удалось прочитать данные Moment в папке. Проверьте файлы и повторите попытку.")
        case .unsupportedVersion:
            return String(localized: "В папке данные более новой версии. Обновите Moment.")
        case .folderUnavailable:
            return String(localized: "Нет доступа к папке. Выберите её заново в «Файлах».")
        }
    }
}
