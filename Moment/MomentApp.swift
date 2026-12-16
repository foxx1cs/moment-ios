import SwiftUI
import UserNotifications

@main
struct MomentApp: App {
    @StateObject private var store = EventStore.shared
    @StateObject private var liveActivities = LiveActivityManager.shared
    @StateObject private var notificationRouter = NotificationRouter.shared

    @Environment(\.scenePhase) private var phase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .id(store.sessionID)
                .onChange(of: phase) { _, state in
                    if state == .background { store.lock() }
                }
                .environmentObject(store)
                .environmentObject(liveActivities)
                .environmentObject(notificationRouter)
                .momentScheme()
                .tint(Palette.tint)
        }
    }
}
