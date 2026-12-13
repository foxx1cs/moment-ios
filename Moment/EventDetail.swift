import SwiftUI

struct EventDetail: View {
    let eventID: UUID
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @State private var showEditor = false
    @State private var confirmDelete = false
    @State private var showGuide = false
    @State private var showShareCard = false
    @State private var showDuplicate = false
    @State private var showFocus = false

    private var event: CountdownEvent? { store.events.first { $0.id == eventID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let event {
                    VStack(alignment: .leading, spacing: 24) {
                        TimelineView(.periodic(from: .distantPast, by: 1)) { context in
                            EventHero(event: event, now: context.date)
                        }
                        if !event.note.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("ДЛЯ МЕНЯ").font(.system(size: 10, weight: .bold)).tracking(2)
                                    .foregroundStyle(Palette.muted)
                                Text(event.note).font(.body).textSelection(.enabled)
                            }.padding(.horizontal, 4)
                        }
                        VStack(spacing: 12) {
                            Button { showFocus = true } label: {
                                Label("На весь экран", systemImage: "arrow.up.left.and.arrow.down.right")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity).padding(16)
                                    .foregroundStyle(Palette.ink)
                                    .background(event.theme.color, in: RoundedRectangle(cornerRadius: 16))
                            }
                            .accessibilityIdentifier("openFocus")
                            ShareLink(item: EventTextShare(event: event), preview: SharePreview(event.title)) {
                                Label("Поделиться отсчётом", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity).padding(16)
                                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                            }
                            Button { showShareCard = true } label: {
                                Label("Создать карточку для публикации", systemImage: "photo")
                                    .frame(maxWidth: .infinity).padding(16)
                                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                            }
                            Button { showDuplicate = true } label: {
                                Label("Создать копию события", systemImage: "plus.square.on.square")
                                    .frame(maxWidth: .infinity).padding(16)
                                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                            }
                            LiveActivityControl(event: event)
                            let pinned = store.archive.pinnedID == event.id
                            if pinned || event.nextOccurrence(after: .now) > .now {
                                Button { store.togglePin(event) } label: {
                                    Label(pinned ? "Открепить" : "Сделать главным",
                                          systemImage: pinned ? "pin.slash" : "pin")
                                        .frame(maxWidth: .infinity).padding(16)
                                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                                }
                                .accessibilityIdentifier("togglePin")
                                Text("Без закрепления на главном экране показывается ближайшее событие.")
                                    .font(.footnote).foregroundStyle(Palette.muted)
                            }
                            Button { showGuide = true } label: {
                                Label("Добавить виджет", systemImage: "lock.rectangle")
                                    .frame(maxWidth: .infinity).padding(16)
                                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                            }
                            Button("Удалить событие", role: .destructive) { confirmDelete = true }
                                .padding(.top, 16)
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                } else {
                    ContentUnavailableView("Событие удалено", systemImage: "calendar.badge.minus")
                }
            }
            .background(Palette.background)
            .navigationTitle("Ваш момент")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.accessibilityIdentifier("closeDetails") }
                ToolbarItem(placement: .primaryAction) {
                    if event != nil { Button("Изменить") { showEditor = true } }
                }
            }
            .fullScreenCover(isPresented: $showFocus) { CountdownFocus(eventID: eventID) }
            .sheet(isPresented: $showEditor) { if let event { EventEditor(event: event) } }
            .sheet(isPresented: $showGuide) { WidgetGuide() }
            .sheet(isPresented: $showShareCard) { if let event { EventImageShareSheet(event: event) } }
            .sheet(isPresented: $showDuplicate) { if let event { EventEditor(event: event, duplicate: true) } }
            .confirmationDialog(store.folderSync?.folder == nil ? "Удалить событие? Оно исчезнет и из виджета." : "Удалить событие на всех синхронизированных устройствах?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let event, store.delete(event) { dismiss() }
                }
                Button("Отмена", role: .cancel) {}
            }
            .alert("Не удалось сохранить", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("Понятно") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
        }
        .preferredColorScheme(.dark)
    }

}

struct EventTextShare: Transferable {
    let event: CountdownEvent

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (share: EventTextShare) in share.message(at: .now) })
    }

    func message(at now: Date) -> String {
        let target = event.nextOccurrence(after: now)
        let remaining = CountdownComponents(deadline: target, now: now)
        let date = target.formatted(.dateTime.day().month(.wide).year().hour().minute().second().timeZone())
        if remaining.isFinished {
            return "\(String(localized: "Момент уже наступил:")) \(event.title)\n\(String(localized: "Дата:")) \(date)"
        }
        let time = "\(remaining.days)\(String(localized: "д")) \(remaining.hours)\(String(localized: "ч")) \(remaining.minutes)\(String(localized: "м")) \(remaining.seconds)\(String(localized: "с"))"
        let recurrence = event.repeatsAnnually ? "\n\(String(localized: "Повторяется каждый год"))" : ""
        return "\(String(localized: "Я жду:")) \(event.title)!\n\(String(localized: "Осталось:")) \(time)\n\(String(localized: "Дата:")) \(date)\(recurrence)"
    }

}

private struct LiveActivityControl: View {
    let event: CountdownEvent
    @EnvironmentObject private var manager: LiveActivityManager
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        TimelineView(.periodic(from: .distantPast, by: 1)) { context in
            let active = manager.isActive(for: event.id)
            let available = manager.canStart(event: event, at: context.date)
            VStack(spacing: 10) {
                Button {
                    busy = true
                    error = nil
                    Task {
                        defer { busy = false }
                        if active {
                            await manager.stop(eventID: event.id)
                        } else {
                            do { try await manager.start(event: event) }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                } label: {
                    Label(active ? "Остановить Live Activity" : "Показать Live Activity",
                          systemImage: active ? "stop.circle" : "bolt.horizontal.circle")
                        .frame(maxWidth: .infinity).padding(16)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                }
                .disabled(busy || (!active && !available))
                Group {
                    if let error {
                        Text(error)
                    } else if !active && !manager.activitiesEnabled {
                        Text("Разрешите Live Activities в настройках iPhone: Настройки → Приложения → Moment → Live Activities.")
                    } else if !active && !available {
                        Text("Live Activity доступна в последние 8 часов перед событием. Её показом управляет iOS.")
                    }
                }
                .font(.footnote).foregroundStyle(Palette.muted)
            }
        }
    }
}
