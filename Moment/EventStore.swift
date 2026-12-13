import SwiftUI
import WidgetKit

@MainActor
final class EventStore: ObservableObject {
    @Published private(set) var archive = EventArchive()
    @Published var errorMessage: String?
    @Published private(set) var isLoaded = false
    @Published private(set) var widgetsAvailable = false

    let folderSync: FolderSync?
    private let localStoreProvider: () throws -> SharedStore
    private let sharedStoreProvider: () throws -> SharedStore
    private let reloadWidgets: () -> Void
    private var reminderTask: Task<Void, Never>?

    convenience init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-no-app-group") {
            var shouldReset = ProcessInfo.processInfo.arguments.contains("--ui-testing-reset")
            self.init(localStoreProvider: {
                let local = try SharedStore.local(fileName: "ui-tests-events.json")
                if shouldReset {
                    try local.write(EventArchive())
                    shouldReset = false
                }
                return local
            }, sharedStoreProvider: { throw SharedStoreError.unavailableGroup })
            return
        }
        #endif
        self.init(localStoreProvider: { try SharedStore.local() },
                  sharedStoreProvider: { try SharedStore.live() }, folderSync: FolderSync())
    }

    init(localStoreProvider: @escaping () throws -> SharedStore,
         sharedStoreProvider: @escaping () throws -> SharedStore,
         folderSync: FolderSync? = nil,
         reloadWidgets: @escaping () -> Void = {
             WidgetCenter.shared.reloadTimelines(ofKind: SharedStore.widgetKind)
         }) {
        self.folderSync = folderSync
        self.localStoreProvider = localStoreProvider
        self.sharedStoreProvider = sharedStoreProvider
        self.reloadWidgets = reloadWidgets
        reload()
    }

    func reload(timeChanged: Bool = false) {
        do {
            let local = try localStoreProvider()
            if !local.hasArchive {
                // Preserve events created by versions that stored only in App Groups.
                let initial: EventArchive
                do {
                    initial = try sharedStoreProvider().read()
                } catch SharedStoreError.unavailableGroup {
                    initial = EventArchive()
                }
                try local.write(initial)
            }
            apply(try local.read(), timeChanged: timeChanged)
            folderSync?.schedule(store: self)
        } catch {
            isLoaded = false
            widgetsAvailable = false
            errorMessage = error.localizedDescription
        }
    }

    var events: [CountdownEvent] { archive.events }

    @discardableResult
    func save(_ event: CountdownEvent) -> Bool {
        var next = archive
        if let index = next.events.firstIndex(where: { $0.id == event.id }) {
            next.events[index] = event
        } else {
            next.events.append(event)
        }
        if archive.events.isEmpty { next.pinnedID = event.id }
        next.recordChange(id: event.id)
        return commit(next, requestReminderPermission: !event.reminderOffsets.isEmpty)
    }

    @discardableResult
    func delete(_ event: CountdownEvent) -> Bool {
        var next = archive
        next.events.removeAll { $0.id == event.id }
        next.recordChange(id: event.id, deleted: true)
        if next.pinnedID == event.id { next.pinnedID = nil }
        return commit(next)
    }

    func togglePin(_ event: CountdownEvent) {
        var next = archive
        next.pinnedID = next.pinnedID == event.id ? nil : event.id
        _ = commit(next)
    }

    @discardableResult
    func mergeImported(_ imported: EventArchive) -> Int? {
        var next = archive
        var knownIDs = Set(next.events.map(\.id))
        var additions: [CountdownEvent] = []
        for event in imported.events where knownIDs.insert(event.id).inserted {
            additions.append(event)
            next.recordChange(id: event.id)
        }
        next.events.append(contentsOf: additions)
        if archive.events.isEmpty {
            if let importedID = imported.pinnedID,
               next.events.contains(where: { $0.id == importedID }) {
                next.pinnedID = importedID
            } else {
                next.pinnedID = additions.first?.id
            }
        }
        guard !additions.isEmpty || next.pinnedID != archive.pinnedID else { return 0 }
        guard commit(next, requestReminderPermission: additions.contains { !$0.reminderOffsets.isEmpty }) else { return nil }
        return additions.count
    }

    private func commit(_ next: EventArchive, requestReminderPermission: Bool = false) -> Bool {
        guard isLoaded else {
            errorMessage = String(localized: "Сначала восстановите доступ к хранилищу и перезапустите приложение. Существующие данные не будут перезаписаны.")
            return false
        }
        do {
            // Saving in the app never depends on widget provisioning or sync.
            try localStoreProvider().write(next)
            apply(next, requestReminderPermission: requestReminderPermission)
            folderSync?.schedule(store: self)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func prepareSync() throws {
        guard isLoaded else { throw SyncError.invalidSnapshot }
        if archive.syncHistory == nil {
            var next = archive
            next.startHistory()
            try localStoreProvider().write(next)
            archive = next
        }
    }

    func acceptSync(_ merged: EventArchive) throws {
        guard isLoaded else { throw SyncError.invalidSnapshot }
        guard merged != archive else { return }
        try localStoreProvider().write(merged)
        apply(merged)
    }

    private func apply(_ next: EventArchive, requestReminderPermission: Bool = false,
                       timeChanged: Bool = false) {
        archive = next
        isLoaded = true
        errorMessage = nil
        syncWidgets(timeChanged: timeChanged)
        scheduleReminders(events: next.events, requestAuthorization: requestReminderPermission)
        Task { await LiveActivityManager.shared.reconcile(events: next.events) }
    }

    func refreshReminders() async {
        guard isLoaded else { return }
        scheduleReminders(events: archive.events)
        await reminderTask?.value
    }

    private func scheduleReminders(events: [CountdownEvent], requestAuthorization: Bool = false) {
        let previous = reminderTask
        reminderTask = Task {
            await previous?.value
            await ReminderScheduler.sync(events: events, requestAuthorization: requestAuthorization)
        }
    }

    private func syncWidgets(timeChanged: Bool) {
        // Local annual dates and system timers can change without a file edit.
        var refresh = timeChanged
        do {
            let shared = try sharedStoreProvider()
            // Do not replace an unreadable pre-existing archive silently.
            let previous = try shared.read()
            let summary = archive.widgetArchive
            if !shared.hasArchive || previous != summary {
                try shared.write(summary)
                refresh = true
            }
            widgetsAvailable = true
        } catch {
            widgetsAvailable = false
            // Widget failures are nonfatal: the local save is already durable.
        }
        if refresh { reloadWidgets() }
    }
}
