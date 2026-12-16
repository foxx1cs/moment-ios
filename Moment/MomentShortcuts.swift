import AppIntents
import Foundation

struct NextMomentIntent: AppIntent {
    static let title: LocalizedStringResource = "Ближайшее событие"
    static let description = IntentDescription("Узнайте, сколько осталось до ближайшего открытого события.")
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    static func next(in archive: EventArchive, at now: Date) -> CountdownEvent? {
        archive.events.filter { !$0.isPrivate && !$0.countsUp && $0.nextOccurrence(after: now) > now }
            .min { $0.nextOccurrence(after: now) < $1.nextOccurrence(after: now) }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let archive = try SharedStore.local().read()
        let now = Date.now
        let text: String
        if let event = Self.next(in: archive, at: now) {
            let time = Duration.seconds(event.remaining(at: now).totalSeconds)
            let remaining = time.formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
            text = event.title + ". " + String(localized: "Осталось: \(remaining)")
        } else {
            text = String(localized: "Нет предстоящих событий для Siri.")
        }
        return .result(value: text, dialog: "\(text)")
    }
}

struct CreateMomentIntent: AppIntent {
    static let title: LocalizedStringResource = "Создать отсчёт"
    static let description = IntentDescription("Добавьте событие с названием и датой.")
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(title: "Название") var name: String
    @Parameter(title: "Дата и время", kind: .dateTime) var date: Date

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let saved = try Self.create(title: name, date: date, store: .shared)
        NotificationRouter.shared.pendingEventID = saved.id
        return .result(dialog: "Событие сохранено.")
    }

    @MainActor
    static func create(title: String, date: Date, store: EventStore, now: Date = .now) throws -> CountdownEvent {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty && clean.count <= 60 else { throw ShortcutError.title }
        guard date > now else { throw ShortcutError.date }
        if !store.isLoaded { store.reload() }
        let newEvent = CountdownEvent(title: clean, date: date, createdAt: now)
        guard store.save(newEvent) else { throw ShortcutError.write }
        return newEvent
    }
}

private enum ShortcutError: LocalizedError {
    case title, date, write
    var errorDescription: String? {
        switch self {
        case .title: return String(localized: "Введите название от 1 до 60 символов.")
        case .date: return String(localized: "Выберите дату и время в будущем.")
        case .write: return String(localized: "Не удалось сохранить событие.")
        }
    }
}

struct MomentCatalogIntent: AppIntent {
    static let title: LocalizedStringResource = "Открыть каталог"
    static var openAppWhenRun: Bool { true }

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationRouter.shared.openCatalog = true
        return .result()
    }
}

struct MomentShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextMomentIntent(), phrases: ["Ближайшее событие в \(.applicationName)"],
                    shortTitle: "Ближайшее событие", systemImageName: "hourglass")
        AppShortcut(intent: CreateMomentIntent(), phrases: ["Создай отсчёт в \(.applicationName)"],
                    shortTitle: "Создать отсчёт", systemImageName: "calendar.badge.plus")
        AppShortcut(intent: MomentCatalogIntent(), phrases: ["Открой каталог \(.applicationName)"],
                    shortTitle: "Открыть каталог", systemImageName: "square.grid.2x2")
    }
}
