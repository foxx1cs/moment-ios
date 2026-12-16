import SwiftUI
import WidgetKit
import LocalAuthentication

@MainActor
final class EventStore: ObservableObject {
    static let shared = EventStore()
    @Published private(set) var archive = EventArchive()
    @Published var errorMessage: String?
    @Published private(set) var isLoaded = false
    @Published private(set) var widgetsAvailable = false

    @Published private(set) var hasPrivateAccess = false
    @Published private(set) var sessionID = UUID()
    private var authentication: LAContext?
    private let authenticate: @MainActor (LAContext, String) async throws -> Bool
    let folderSync: FolderSync?
    private let localStoreProvider: () throws -> SharedStore
    private let sharedStoreProvider: () throws -> SharedStore
    private let reloadWidgets: () -> Void
    private let managesSystemServices: Bool
    private var reminderTask: Task<Void, Never>?

    convenience init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-no-app-group") {
            let arguments = ProcessInfo.processInfo.arguments
            var shouldReset = arguments.contains("--ui-testing-reset")
            self.init(localStoreProvider: {
                let local = try SharedStore.local(fileName: "ui-tests-events.json")
                if shouldReset {
                    var fixture = EventArchive()
                    if arguments.contains("--ui-testing-finish") {
                        fixture.events = [CountdownEvent(title: "Launch day", date: .now.addingTimeInterval(12),
                                                        appearance: CardAppearance(clock: .ring, scene: .stars))]
                    } else if arguments.contains("--ui-testing-locked") {
                        fixture.events = [CountdownEvent(title: "Hidden title", date: .now,
                                                        note: "Sensitive note", isPrivate: true)]
                    }
                    try local.write(fixture)
                    shouldReset = false
                }
                return local
            }, sharedStoreProvider: { throw SharedStoreError.unavailableGroup }, managesSystemServices: true)
            return
        }
        #endif
        self.init(localStoreProvider: { try SharedStore.local() },
                  sharedStoreProvider: { try SharedStore.live() }, folderSync: FolderSync(), managesSystemServices: true)
    }

    init(localStoreProvider: @escaping () throws -> SharedStore,
         sharedStoreProvider: @escaping () throws -> SharedStore,
         folderSync: FolderSync? = nil,
         managesSystemServices: Bool = false,
         authenticate: @escaping @MainActor (LAContext, String) async throws -> Bool = { context, reason in
             try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
         },
         reloadWidgets: @escaping () -> Void = {
             WidgetCenter.shared.reloadTimelines(ofKind: SharedStore.widgetKind)
         }) {
        self.folderSync = folderSync
        self.managesSystemServices = managesSystemServices
        self.authenticate = authenticate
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
            var loaded = try local.read()
            let priorCount = loaded.trash?.count
            loaded.cleanTrash(at: .now)
            if loaded.trash?.count != priorCount { try local.write(loaded) }
            apply(loaded, timeChanged: timeChanged)
            folderSync?.schedule(store: self)
        } catch {
            isLoaded = false
            widgetsAvailable = false
            errorMessage = error.localizedDescription
        }
    }

    var visibleArchive: EventArchive { hasPrivateAccess ? archive : archive.publicArchive }
    var events: [CountdownEvent] { visibleArchive.events }
    var hasPrivateEvents: Bool {
        archive.events.contains(where: { $0.isPrivate }) || archive.trash?.contains(where: { $0.event.isPrivate }) == true
    }
    var deletedEvents: [DeletedEvent] {
        (archive.trash ?? []).filter { $0.expiresAt > .now && (hasPrivateAccess || !$0.event.isPrivate) }
    }

    func unlock() async throws {
        if hasPrivateAccess { return }
        let context = LAContext()
        authentication?.invalidate()
        authentication = context
        defer { if authentication === context { authentication = nil } }
        let reason = String(localized: "Открыть личные события в Moment")
        let passed = try await authenticate(context, reason)
        guard passed, authentication === context else { throw CancellationError() }
        hasPrivateAccess = true
    }

    func lock() {
        authentication?.invalidate()
        authentication = nil
        guard hasPrivateAccess else { return }
        hasPrivateAccess = false
        // Discard any sheets or drafts that could contain previously visible details.
        sessionID = UUID()
    }

    private func allowed(_ event: CountdownEvent) -> Bool {
        let wasPrivate = archive.protectedIDs.contains(event.id)
        if hasPrivateAccess || (!wasPrivate && !event.isPrivate) { return true }
        errorMessage = String(localized: "Сначала откройте личные события.")
        return false
    }

    @discardableResult
    func save(_ event: CountdownEvent) -> Bool {
        guard allowed(event) else { return false }
        var next = archive
        if let index = next.events.firstIndex(where: { $0.id == event.id }) {
            next.events[index] = event
        } else {
            next.events.append(event)
        }
        if archive.events.isEmpty { next.pinnedID = event.id }
        if !event.isPrivate || next.syncHistory?[event.id.uuidString] != nil {
            next.recordChange(id: event.id, deleted: event.isPrivate)
        }
        next.cleanTrash(at: .now)
        return commit(next, requestReminderPermission: !event.reminderOffsets.isEmpty)
    }

    @discardableResult
    func delete(_ event: CountdownEvent) -> Bool {
        guard let current = archive.events.first(where: { $0.id == event.id }), allowed(current) else { return false }
        var next = archive
        next.events.removeAll { $0.id == event.id }
        next.moveToTrash(current, now: .now)
        if !current.isPrivate { next.recordChange(id: event.id, deleted: true) }
        if next.pinnedID == event.id { next.pinnedID = nil }
        return commit(next)
    }

    @discardableResult
    func restore(_ id: UUID) -> Bool {
        guard let deleted = deletedEvents.first(where: { $0.id == id }),
              !archive.events.contains(where: { $0.id == id }) else { return false }
        return save(deleted.event)
    }

    @discardableResult
    func erase(_ id: UUID) -> Bool {
        guard deletedEvents.contains(where: { $0.id == id }) else { return false }
        var next = archive
        next.trash?.removeAll(where: { $0.id == id })
        next.cleanTrash(at: .now)
        return commit(next)
    }

    func togglePin(_ event: CountdownEvent) {
        guard allowed(event), archive.events.contains(where: { $0.id == event.id }) else { return }
        var next = archive
        next.pinnedID = next.pinnedID == event.id ? nil : event.id
        _ = commit(next)
    }

    @discardableResult
    func mergeImported(_ imported: EventArchive) -> Int? {
        var next = archive
        var knownIDs = Set(next.events.map(\.id)).union(next.protectedIDs)
        var additions: [CountdownEvent] = []
        for event in imported.events where !event.isPrivate && knownIDs.insert(event.id).inserted {
            additions.append(event)
            next.recordChange(id: event.id)
        }
        next.events.append(contentsOf: additions)
        next.cleanTrash(at: .now)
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
        guard managesSystemServices else { return }
        CelebrationCenter.shared.follow(next.events)
        scheduleReminders(events: next.events, requestAuthorization: requestReminderPermission)
        Task { await LiveActivityManager.shared.reconcile(events: next.events.filter { $0.canStartLiveActivity }) }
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
