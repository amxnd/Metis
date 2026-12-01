import EventKit
import Foundation

enum CalendarImportError: LocalizedError {
    case accessDenied

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            "Calendar access is off. Enable the Calendars capability in Swift Playgrounds and allow access in iPad Settings, then try again. You can keep adding your routine manually."
        }
    }
}

@MainActor
enum CalendarImportService {
    static func importEvents(forWeekContaining date: Date, calendar: Calendar = .current) async throws -> [ScheduleCommitment] {
        let eventStore = EKEventStore()
        let status = EKEventStore.authorizationStatus(for: .event)

        if status == .notDetermined {
            let allowed = try await eventStore.requestFullAccessToEvents()
            guard allowed else { throw CalendarImportError.accessDenied }
        } else if status != .fullAccess {
            throw CalendarImportError.accessDenied
        }

        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return [] }
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)

        return eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > $0.startDate }
            .map { event in
                let components = calendar.dateComponents([.hour, .minute, .weekday], from: event.startDate)
                let minute = (components.hour ?? 0) * 60 + (components.minute ?? 0)
                let duration = max(15, Int(ceil(event.endDate.timeIntervalSince(event.startDate) / 60)))
                let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines)
                return ScheduleCommitment(
                    title: (title?.isEmpty == false ? title : nil) ?? "Calendar event",
                    kind: .commitment,
                    weekday: components.weekday ?? 1,
                    startMinute: minute,
                    durationMinutes: duration,
                    specificDate: event.startDate,
                    source: .calendar,
                    externalIdentifier: event.eventIdentifier
                )
            }
            .sorted { ($0.specificDate ?? .distantPast) < ($1.specificDate ?? .distantPast) }
    }
}
