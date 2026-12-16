import Foundation
import Combine
import UserNotifications

enum ReminderScheduler {
    static let identifierPrefix = "moment.reminder."

    // Express an absolute fire date unambiguously even when local clocks repeat an hour.
    static func triggerComponents(for date: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        parts.calendar = calendar
        parts.timeZone = calendar.timeZone
        return parts
    }

    static func stalePrivateTitle(_ request: UNNotificationRequest, protected: Set<String>) -> String? {
        guard request.identifier.hasPrefix(identifierPrefix) else { return nil }
        let id = request.content.userInfo["eventID"] as? String
            ?? String(request.identifier.dropFirst(identifierPrefix.count).prefix(36))
        guard protected.contains(id), request.content.title != String(localized: "Личное событие") else { return nil }
        return request.identifier
    }

    static func sync(events: [CountdownEvent], requestAuthorization: Bool) async {
        let center = UNUserNotificationCenter.current()
        let protected = Set(events.lazy.filter(\.isPrivate).map { $0.id.uuidString })
        let existing = await center.pendingNotificationRequests()
        if !protected.isEmpty {
            // Remove public titles first, even if a replacement request later fails.
            let old = existing.compactMap { stalePrivateTitle($0, protected: protected) }
            if !old.isEmpty { center.removePendingNotificationRequests(withIdentifiers: old) }
            let delivered = await center.deliveredNotifications()
            let stale = delivered.compactMap { stalePrivateTitle($0.request, protected: protected) }
            if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }
        }
        let existingIDs = existing.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) }

        let now = Date.now
        let reminders = ReminderPlan.make(events: events, now: now)

        guard !reminders.isEmpty else {
            center.removePendingNotificationRequests(withIdentifiers: existingIDs)
            return
        }

        let settings = await center.notificationSettings()
        var isAuthorized = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
            || settings.authorizationStatus == .ephemeral

        if settings.authorizationStatus == .notDetermined, requestAuthorization {
            isAuthorized = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
        guard isAuthorized else {
            center.removePendingNotificationRequests(withIdentifiers: existingIDs)
            return
        }

        let desiredIDs = Set(reminders.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: existingIDs.filter { !desiredIDs.contains($0) })

        let requests = Dictionary(uniqueKeysWithValues: existing.map { ($0.identifier, $0) })
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.event.reminderTitle
            content.body = reminder.offset == 0
                ? String(localized: "Настал момент, которого вы ждали.")
                : String(localized: "Скоро наступит ваш момент.")
            content.sound = .default
            content.userInfo = ["eventID": reminder.event.id.uuidString]

            let components = triggerComponents(for: reminder.fireDate)
            if let current = requests[reminder.identifier],
               current.content.title == content.title, current.content.body == content.body,
               let trigger = current.trigger as? UNCalendarNotificationTrigger,
               trigger.dateComponents == components { continue }
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

}

@MainActor
final class NotificationRouter: ObservableObject {
    static let shared = NotificationRouter()
    @Published var pendingEventID: UUID?
    @Published var openCatalog = false
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let value = response.notification.request.content.userInfo["eventID"] as? String
        Task { @MainActor in
            if let value, let id = UUID(uuidString: value) {
                NotificationRouter.shared.pendingEventID = id
            }
            completionHandler()
        }
    }
}
