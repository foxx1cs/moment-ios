import SwiftUI
import UserNotifications
import UIKit

struct NotificationStatusView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus?
    @State private var pending: [Scheduled] = []
    @State private var error: String?

    private struct Scheduled: Identifiable {
        let id: String
        let title: String
        let date: Date
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Разрешение") {
                    if let status {
                        if status == .notDetermined {
                            Button("Разрешить уведомления") { Task { await requestAccess() } }
                        } else {
                            let allowed = status == .authorized || status == .provisional || status == .ephemeral
                            Label(allowed ? "Уведомления разрешены" : "Уведомления выключены",
                                  systemImage: allowed ? "bell.badge" : "bell.slash")
                            Button("Открыть настройки") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                        }
                    } else {
                        ProgressView()
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.orange) }
                }
                Section {
                    LabeledContent("Количество", value: "\(pending.count) / \(ReminderPlan.maximumPending)")
                    ForEach(pending) { reminder in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(reminder.title).font(.headline)
                            Text(reminder.date.formatted(date: .abbreviated, time: .standard))
                                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Запланированные напоминания")
                } footer: {
                    Text("iOS показывает уведомления с учётом режима фокусирования. При открытии Moment список обновляется.")
                }
            }
            .navigationTitle("Состояние уведомлений")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .task(id: scenePhase) { if scenePhase == .active { await refresh() } }
            .refreshable { await refresh() }
        }
        .preferredColorScheme(.dark)
    }

    private func requestAccess() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            error = nil
            await refresh()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func refresh() async {
        let center = UNUserNotificationCenter.current()
        status = await center.notificationSettings().authorizationStatus
        await store.refreshReminders()
        let requests = await center.pendingNotificationRequests()
        pending = requests.compactMap { request -> Scheduled? in
            guard request.identifier.hasPrefix(ReminderScheduler.identifierPrefix),
                  let trigger = request.trigger as? UNCalendarNotificationTrigger,
                  let date = trigger.nextTriggerDate() else { return nil }
            return Scheduled(id: request.identifier, title: request.content.title, date: date)
        }.sorted { $0.date < $1.date }
    }
}
