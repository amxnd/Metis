import SwiftUI
import UserNotifications

@main
struct MetisApp: App {
    @StateObject private var store = MetisStore()
    @AppStorage("metis.darkMode") private var darkMode = false

    var body: some Scene {
        WindowGroup {
            MetisRootView()
                .environmentObject(store)
                .preferredColorScheme(darkMode ? .dark : .light)
        }
    }
}

final class MetisNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = MetisNotificationDelegate()

    static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

