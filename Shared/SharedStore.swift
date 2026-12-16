import Foundation

struct EventArchive: Codable, Equatable, Sendable {
    var events: [CountdownEvent] = []
    var pinnedID: UUID?

    // Revision metadata is excluded from user backups and widget copies.
    var syncHistory: [String: EventRevision]?
    var trash: [DeletedEvent]?

    var pinnedEvent: CountdownEvent? { featured(at: .now) }

    func featured(at now: Date) -> CountdownEvent? {
        var upcoming: (event: CountdownEvent, date: Date)?
        var latest: (event: CountdownEvent, date: Date)?
        var since: CountdownEvent?
        for event in events {
            if event.countsUp {
                if event.id == pinnedID { return event }
                if since == nil || event.date > since!.date { since = event }
                continue
            }
            let date = event.nextOccurrence(after: now)
            if date > now {
                if event.id == pinnedID { return event }
                if date < (upcoming?.date ?? .distantFuture) { upcoming = (event, date) }
            } else if date > (latest?.date ?? .distantPast) {
                latest = (event, date)
            }
        }
        return upcoming?.event ?? since ?? latest?.event
    }

    var widgetArchive: EventArchive {
        let visible = publicArchive
        let summaries = visible.events.map { event in
            var summary = event
            summary.photoData = nil
            summary.note = ""
            return summary
        }
        return EventArchive(events: summaries, pinnedID: visible.pinnedID)
    }

}

struct EventRevision: Codable, Equatable, Comparable, Sendable {
    let timestamp: Date
    let changeID: UUID
    let deleted: Bool

    static func < (lhs: EventRevision, rhs: EventRevision) -> Bool {
        if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
        return lhs.changeID.uuidString < rhs.changeID.uuidString
    }
}

enum SharedStoreError: LocalizedError {
    case unavailableGroup
    var errorDescription: String? {
        String(localized: "Общее хранилище недоступно. Проверьте App Groups у приложения и виджета в Xcode.")
    }
}

struct SharedStore {
    static let widgetKind = "MomentCountdown"
    private let fileURL: URL

    private let protectWhenLocked: Bool

    init(fileURL: URL, protectWhenLocked: Bool = false) {
        self.fileURL = fileURL
        self.protectWhenLocked = protectWhenLocked
    }

    var hasArchive: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    static func local(fileName: String = "events-v1.json") throws -> SharedStore {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                 in: .userDomainMask,
                                                 appropriateFor: nil, create: true)
        let directory = support.appendingPathComponent("Moment", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return SharedStore(fileURL: directory.appendingPathComponent(fileName), protectWhenLocked: true)
    }

    static func live() throws -> SharedStore {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: group
              ) else { throw SharedStoreError.unavailableGroup }
        return SharedStore(fileURL: container.appendingPathComponent("events-v1.json"))
    }

    func read() throws -> EventArchive {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return EventArchive() }
        return try JSONDecoder().decode(EventArchive.self, from: Data(contentsOf: fileURL))
    }

    func write(_ archive: EventArchive) throws {
        let data = try JSONEncoder().encode(archive)
        try data.write(to: fileURL, options: protectWhenLocked ? [.atomic, .completeFileProtection] : .atomic)
    }
}
