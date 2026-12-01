import SwiftUI
import UserNotifications

@main
struct MetisApp: App {
    @StateObject private var store = MetisStore()
    @AppStorage("metis.darkMode") private var darkMode = false

    init() {
        UNUserNotificationCenter.current().delegate = MetisNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            MetisRootView()
                .environmentObject(store)
                .preferredColorScheme(darkMode ? .dark : .light)
        }
    }
}

private final class MetisNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = MetisNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

