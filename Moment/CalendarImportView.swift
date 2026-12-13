import SwiftUI
import EventKit

private actor CalendarReader {
    private let store = EKEventStore()

    func upcoming() async throws -> [CountdownEvent]? {
        guard try await store.requestFullAccessToEvents() else { return nil }
        let now = Date.now
        let end = Calendar.current.date(byAdding: .year, value: 1, to: now) ?? now
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        // Recurring calendar occurrences may share an eventIdentifier.
        return store.events(matching: predicate).compactMap { event -> CountdownEvent? in
            guard let start = event.startDate, start > now, event.status != .canceled else { return nil }
            let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return CountdownEvent(title: title.isEmpty ? "Moment" : String(title.prefix(60)),
                                  date: start, timeZoneID: event.isAllDay ? nil : event.timeZone?.identifier)
        }.sorted { $0.date < $1.date }
    }
}

struct CalendarImportView: View {
    let onSelect: (CountdownEvent) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var reader = CalendarReader()
    @State private var events: [CountdownEvent] = []
    @State private var query = ""
    @State private var denied = false
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView()
                } else if denied {
                    ContentUnavailableView {
                        Label("Нет доступа к календарю", systemImage: "calendar.badge.exclamationmark")
                    } description: {
                        Text("Разрешите доступ к календарю в настройках iPhone.")
                    } actions: {
                        Button("Открыть настройки") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                } else if let failure {
                    ContentUnavailableView {
                        Label("Не удалось открыть календарь", systemImage: "calendar.badge.exclamationmark")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button("Повторить") { Task { await refresh() } }
                    }
                } else if events.isEmpty {
                    ContentUnavailableView("Событий не найдено", systemImage: "calendar",
                                           description: Text("В ближайший год нет будущих событий."))
                } else {
                    let matches = events.filter { query.isEmpty || $0.title.localizedStandardContains(query) }
                    List(matches) { event in
                        Button { onSelect(event) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(event.title)
                                Text(event.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .overlay { if matches.isEmpty { ContentUnavailableView.search(text: query) } }
                    .searchable(text: $query, prompt: "Поиск в календаре")
                }
            }
            .navigationTitle("Импорт из календаря")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .task { await refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && !loading { Task { await refresh() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func refresh() async {
        loading = true
        failure = nil
        denied = false
        do {
            let upcoming = try await reader.upcoming()
            denied = upcoming == nil
            events = upcoming ?? []
        } catch {
            failure = error.localizedDescription
        }
        loading = false
    }
}
