import Foundation
import Combine

struct SyncFolder: Codable, Sendable {
    let bookmark: Data
    let name: String
    let writerID: UUID

    init(url: URL, writerID: UUID = UUID()) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil,
                                        relativeTo: nil)
        name = url.lastPathComponent
        self.writerID = writerID
    }

    static func settingsURL() throws -> URL {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory,
                                                     in: .userDomainMask, appropriateFor: nil, create: true)
        return directory.appendingPathComponent("Moment-SyncFolder.json")
    }

    func exchange(_ archive: EventArchive) async throws -> EventArchive {
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil,
                          bookmarkDataIsStale: &stale)
        guard !stale else { throw SyncError.folderUnavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Self.exchange(archive, in: url, writerID: writerID)
    }

    // File providers can suspend reads while downloading. Run outside the UI actor.
    static func exchange(_ archive: EventArchive, in folder: URL, writerID: UUID) throws -> EventArchive {
        let files = try coordinate(reading: folder) { url in
            try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        }
        var snapshot = try SyncSnapshot(archive: archive)
        let filename = "Moment-\(writerID.uuidString).json"
        var previous: SyncSnapshot?
        for file in files {
            let name = file.lastPathComponent
            guard name.hasPrefix("Moment-"), file.pathExtension == "json",
                  UUID(uuidString: String(file.deletingPathExtension().lastPathComponent.dropFirst(7))) != nil
            else { continue }
            let remote = try coordinate(reading: file) { url in
                try JSONDecoder().decode(SyncSnapshot.self, from: Data(contentsOf: url))
            }
            try snapshot.merge(remote)
            if name == filename { previous = remote }
        }
        snapshot.suppressPublicCopies(of: archive)
        if previous != snapshot {
            let data = try JSONEncoder().encode(snapshot)
            let destination = folder.appendingPathComponent(filename)
            var error: NSError?
            var result: Result<Void, Error>?
            NSFileCoordinator().coordinate(writingItemAt: destination, options: .forReplacing, error: &error) { url in
                result = Result { try data.write(to: url, options: .atomic) }
            }
            if let error { throw error }
            guard let result else { throw SyncError.folderUnavailable }
            try result.get()
        }
        return snapshot.applying(to: archive)
    }

    private static func coordinate<T>(reading url: URL, read: (URL) throws -> T) throws -> T {
        var error: NSError?
        var result: Result<T, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { location in
            result = Result { try read(location) }
        }
        if let error { throw error }
        guard let result else { throw SyncError.folderUnavailable }
        return try result.get()
    }
}

@MainActor
final class FolderSync: ObservableObject {
    @Published private(set) var folder: SyncFolder?
    @Published private(set) var working = false
    @Published private(set) var lastExchange: Date?
    @Published var message: String?
    private var pending = false
    private var nextFolder: SyncFolder?

    init() {
        do {
            let url = try SyncFolder.settingsURL()
            if FileManager.default.fileExists(atPath: url.path) {
                folder = try JSONDecoder().decode(SyncFolder.self, from: Data(contentsOf: url))
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func connect(to url: URL, store: EventStore) {
        do {
            // The picker can reactivate the app and start a refresh just before it returns.
            let connection = try SyncFolder(url: url, writerID: folder?.writerID ?? UUID())
            if working {
                nextFolder = connection
            } else {
                activate(connection, store: store)
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func activate(_ connection: SyncFolder, store: EventStore) {
        do {
            var settings = try SyncFolder.settingsURL()
            try JSONEncoder().encode(connection).write(to: settings, options: .atomic)
            // Another installation restored from this phone must use a different writer ID.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? settings.setResourceValues(values)
            folder = connection
            lastExchange = nil
            schedule(store: store)
        } catch {
            message = error.localizedDescription
        }
    }

    func disconnect() {
        guard !working else { return }
        do {
            try FileManager.default.removeItem(at: SyncFolder.settingsURL())
            folder = nil
            message = nil
            lastExchange = nil
        } catch {
            message = error.localizedDescription
        }
    }

    func schedule(store: EventStore) {
        guard let folder, store.isLoaded else { return }
        if working {
            pending = true
            return
        }
        working = true
        message = nil
        Task {
            defer {
                working = false
                if let connection = nextFolder {
                    nextFolder = nil
                    activate(connection, store: store)
                }
            }
            repeat {
                pending = false
                do {
                    try store.prepareSync()
                    let local = store.archive
                    let merged = try await folder.exchange(local)
                    // A save while the provider was fetching files queues a new pass.
                    // Never replace that edit with the snapshot we started with.
                    guard store.isLoaded, store.archive == local, nextFolder == nil else { continue }
                    try store.acceptSync(merged)
                    lastExchange = .now
                    message = nil
                } catch {
                    message = error.localizedDescription
                }
            } while pending && store.isLoaded && nextFolder == nil
        }
    }
}
