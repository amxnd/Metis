import Foundation
import UserNotifications

enum StudyReminderScheduler {
    private static let center = UNUserNotificationCenter.current()

    static func schedule(for block: PlanBlock, preferences: PlannerPreferences) {
        let prefix = identifierPrefix(for: block.id)
        center.getPendingNotificationRequests { requests in
            let oldIDs = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)

            guard preferences.studyRemindersEnabled,
                  block.kind == .study,
                  block.status != .completed,
                  block.status != .declined else { return }
            let reminderDate = block.startAt.addingTimeInterval(TimeInterval(-preferences.studyReminderMinutesBefore * 60))
            guard reminderDate.timeIntervalSinceNow > 1 else { return }

            let content = UNMutableNotificationContent()
            content.title = "Study session coming up"
            if preferences.studyReminderMinutesBefore == 0 {
                content.body = "[Study] \(block.title) is scheduled to start now."
            } else {
                content.body = "[Study] \(block.title) starts in \(leadTimeText(preferences.studyReminderMinutesBefore))."
            }
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: reminderDate.timeIntervalSinceNow, repeats: false)
            let request = UNNotificationRequest(identifier: prefix + "reminder", content: content, trigger: trigger)

            center.getNotificationSettings { settings in
                if settings.authorizationStatus == .notDetermined {
                    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                        if granted { center.add(request) }
                    }
                } else if settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                    || settings.authorizationStatus == .ephemeral {
                    center.add(request)
                }
            }
        }
    }

    static func cancel(for planBlockID: UUID) {
        let prefix = identifierPrefix(for: planBlockID)
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private static func identifierPrefix(for planBlockID: UUID) -> String {
        "metis.study.\(planBlockID.uuidString)."
    }

    private static func leadTimeText(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) minutes" }
        if minutes.isMultiple(of: 60) {
            let hours = minutes / 60
            return "\(hours) \(hours == 1 ? "hour" : "hours")"
        }
        return "\(minutes) minutes"
    }
}

