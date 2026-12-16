import Foundation

enum ClockStyle: String, Codable, CaseIterable, Sendable {
    case digital, flip, minimal, ring
}

enum SceneStyle: String, Codable, CaseIterable, Sendable {
    case classic, stars, aurora, rain, neon, sunset
}

enum CardFont: String, Codable, CaseIterable, Sendable {
    case rounded, serif, mono, standard
}

struct CardAppearance: Codable, Equatable, Sendable {
    var clock: ClockStyle = .digital
    var scene: SceneStyle = .classic
    var typeface: CardFont = .rounded
    var endColor: EventTheme?
    var blur: Double = 0
    var numbersFirst = false

    var blurRadius: Double { min(24, max(0, blur)) }
}

struct DeletedEvent: Identifiable, Codable, Equatable, Sendable {
    let event: CountdownEvent
    let deletedAt: Date
    var id: UUID { event.id }
    var expiresAt: Date { deletedAt.addingTimeInterval(30 * 86_400) }
}

extension CountdownEvent {
    var isExternal: Bool { !isPrivate }
    var canStartLiveActivity: Bool { !isPrivate && !countsUp }

    func displayTime(at now: Date) -> CountdownComponents {
        countsUp ? CountdownComponents(since: date, now: now) : remaining(at: now)
    }

    var reminderTitle: String {
        isPrivate ? String(localized: "Личное событие") : title
    }
}

extension EventArchive {
    var protectedIDs: Set<UUID> {
        var ids = Set(events.lazy.filter(\.isPrivate).map(\.id))
        ids.formUnion((trash ?? []).lazy.filter { $0.event.isPrivate }.map(\.id))
        return ids
    }

    var publicArchive: EventArchive {
        let visible = events.filter(\.isExternal)
        return EventArchive(events: visible,
                            pinnedID: visible.contains(where: { $0.id == pinnedID }) ? pinnedID : nil)
    }

    mutating func moveToTrash(_ event: CountdownEvent, now: Date) {
        var kept = trash ?? []
        kept.removeAll { $0.id == event.id || $0.expiresAt <= now }
        kept.insert(DeletedEvent(event: event, deletedAt: now), at: 0)
        trash = kept
    }

    mutating func cleanTrash(at now: Date) {
        guard let trash else { return }
        let live = Set(events.map(\.id))
        let kept = trash.filter { $0.expiresAt > now && !live.contains($0.id) }
        self.trash = kept.isEmpty ? nil : kept
    }
}
