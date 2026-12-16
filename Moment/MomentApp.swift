import SwiftUI
import UserNotifications
import UIKit

@main
struct MomentApp: App {
    @StateObject private var store = EventStore.shared
    @StateObject private var shield = PrivacyShield()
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
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    if store.hasPrivateAccess { shield.coverWindows() }
                }
                .onChange(of: phase) { _, state in
                    if state == .background { store.lock() }
                    if state == .active { shield.removeCovers() }
                }
                .environmentObject(store)
                .environmentObject(liveActivities)
                .environmentObject(notificationRouter)
                .momentScheme()
                .tint(Palette.tint)
        }
    }
}

// Cover the entire window, including presented sheets, before iOS takes
// the app switcher snapshot. Authentication sheets only move to .inactive.
@MainActor
private final class PrivacyShield: ObservableObject {
    private var covers: [UIView] = []

    func coverWindows() {
        guard covers.isEmpty else { return }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows where !window.isHidden && window.windowLevel == .normal {
                let cover = UIView(frame: window.bounds)
                cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                cover.backgroundColor = UIColor(Palette.night)
                let lock = UIImageView(image: UIImage(systemName: "lock.fill"))
                lock.tintColor = UIColor(Palette.aqua)
                lock.frame.size = CGSize(width: 32, height: 36)
                lock.contentMode = .scaleAspectFit
                lock.center = CGPoint(x: cover.bounds.midX, y: cover.bounds.midY)
                lock.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin,
                                         .flexibleTopMargin, .flexibleBottomMargin]
                cover.addSubview(lock)
                window.addSubview(cover)
                covers.append(cover)
            }
        }
    }

    func removeCovers() {
        for cover in covers { cover.removeFromSuperview() }
        covers.removeAll()
    }
}
