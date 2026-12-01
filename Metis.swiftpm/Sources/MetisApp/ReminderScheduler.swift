import Foundation
import UserNotifications

enum ReminderScheduler {
    private static let center = UNUserNotificationCenter.current()

    static func schedule(for assignment: Assignment) {
        let prefix = identifierPrefix(for: assignment.id)
        center.getPendingNotificationRequests { requests in
            let oldIDs = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
            guard assignment.status != .submitted && assignment.status != .graded else { return }

            var reminders: [(date: Date, body: String)] = assignment.effectiveReminderOffsetsMinutes.map { minutes in
                let date = assignment.dueDate.addingTimeInterval(TimeInterval(-minutes * 60))
                return (date, reminderText(minutes: minutes, title: assignment.title))
            }
            if let customDate = assignment.customReminderDate, customDate < assignment.dueDate {
                reminders.append((customDate, "Your custom reminder: \(assignment.title) is coming due."))
            }
            reminders = reminders.filter { $0.date.timeIntervalSinceNow > 1 }
            guard !reminders.isEmpty else { return }

            func addReminders() {
                for (index, reminder) in reminders.enumerated() {
                    let content = UNMutableNotificationContent()
                    content.title = "Assignment deadline"
                    content.body = reminder.body
                    content.sound = .default
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: reminder.date.timeIntervalSinceNow, repeats: false)
                    let request = UNNotificationRequest(
                        identifier: prefix + String(index),
                        content: content,
                        trigger: trigger
                    )
                    center.add(request)
                }
            }

            center.getNotificationSettings { settings in
                if settings.authorizationStatus == .notDetermined {
                    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                        if granted { addReminders() }
                    }
                } else if settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                    || settings.authorizationStatus == .ephemeral {
                    addReminders()
                }
            }
        }
    }

    static func cancel(for assignmentID: UUID) {
        let prefix = identifierPrefix(for: assignmentID)
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private static func identifierPrefix(for assignmentID: UUID) -> String {
        "metis.deadline.\(assignmentID.uuidString)."
    }

    private static func reminderText(minutes: Int, title: String) -> String {
        switch minutes {
        case 0: return "\(title) is due now."
        case 1..<60: return "\(title) is due in \(minutes) minutes."
        case 60..<1440:
            let hours = minutes / 60
            return "\(title) is due in \(hours) \(hours == 1 ? "hour" : "hours")."
        default:
            let days = minutes / 1440
            return "\(title) is due in \(days) \(days == 1 ? "day" : "days")."
        }
    }
}

