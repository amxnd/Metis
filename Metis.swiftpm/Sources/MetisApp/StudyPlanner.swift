import Foundation

struct PlanGenerationResult {
    var blocks: [PlanBlock]
    var scheduledStudyMinutes: Int
    var unscheduledStudyMinutes: Int
}

/// A deterministic, on-device scheduler. It uses assignment effort and deadlines,
/// then fits sessions into the student's free windows around their routine.
enum StudyPlanner {
    static func generate(
        weekContaining referenceDate: Date,
        assignments: [Assignment],
        commitments: [ScheduleCommitment],
        preferences: PlannerPreferences,
        breakMinutes: Int = 10,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PlanGenerationResult {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: referenceDate)?.start ?? calendar.startOfDay(for: referenceDate)
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        guard days.count == 7 else { return PlanGenerationResult(blocks: [], scheduledStudyMinutes: 0, unscheduledStudyMinutes: 0) }

        var blocks: [PlanBlock] = []
        var busyByDay = Array(repeating: [DateInterval](), count: 7)
        var dailyStudyMinutes = Array(repeating: 0, count: 7)

        for item in commitments {
            for (index, day) in days.enumerated() {
                let eventStart: Date?
                if let specificDate = item.specificDate {
                    eventStart = calendar.isDate(specificDate, inSameDayAs: day) ? specificDate : nil
                } else if calendar.component(.weekday, from: day) == item.weekday {
                    eventStart = date(on: day, minuteOfDay: item.startMinute, calendar: calendar)
                } else {
                    eventStart = nil
                }
                guard let eventStart else { continue }
                let end = eventStart.addingTimeInterval(TimeInterval(max(1, item.durationMinutes)) * 60)
                busyByDay[index].append(DateInterval(start: eventStart, end: end))
            }
        }

        if preferences.outingsEnabled {
            for (index, day) in days.enumerated() where preferences.outingWeekdays.contains(calendar.component(.weekday, from: day)) {
                let duration = max(30, preferences.outingDurationMinutes)
                guard let preferredStart = date(on: day, minuteOfDay: preferences.outingStartMinute, calendar: calendar) else { continue }
                let dayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))?.addingTimeInterval(-60) ?? preferredStart.addingTimeInterval(6 * 60 * 60)
                let start = freeSlot(
                    from: preferredStart,
                    until: dayEnd,
                    minutes: duration,
                    busy: busyByDay[index],
                    dueDate: .distantFuture,
                    calendar: calendar
                )
                guard let start, start >= now else { continue }
                blocks.append(PlanBlock(
                    title: "Flexible outing time",
                    kind: .outing,
                    startAt: start,
                    durationMinutes: duration,
                    status: .accepted
                ))
                busyByDay[index].append(DateInterval(start: start, end: start.addingTimeInterval(TimeInterval(duration) * 60)))
            }
        }

        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart.addingTimeInterval(7 * 24 * 60 * 60)
        let openAssignments = assignments.filter { $0.status == .notStarted || $0.status == .inProgress }
            .filter { $0.dueDate <= weekEnd.addingTimeInterval(7 * 24 * 60 * 60) }
            .sorted {
                if $0.dueDate != $1.dueDate { return $0.dueDate < $1.dueDate }
                return priorityRank($0.priority) > priorityRank($1.priority)
            }

        var totalScheduled = 0
        var totalUnscheduled = 0
        let maxPerDay = max(0, preferences.maximumStudyMinutesPerDay)
        let sessionLength = max(15, preferences.sessionMinutes)
        let openingMinute = min(max(0, preferences.earliestStudyMinute), 23 * 60 + 45)
        let closingMinute = min(max(openingMinute, preferences.latestStudyMinute), 24 * 60)
        let today = calendar.startOfDay(for: now)

        for assignment in openAssignments {
            let workload: Int
            if assignment.dueDate < weekEnd {
                workload = max(0, assignment.estimatedMinutes)
            } else {
                // Give work due next week a useful first step without filling this
                // whole week with every distant deadline.
                workload = min(max(0, assignment.estimatedMinutes), max(sessionLength, assignment.estimatedMinutes / 2))
            }
            var remaining = workload
            let dueDay = calendar.startOfDay(for: assignment.dueDate)
            let eligibleDays = days.indices.filter { index in
                days[index] >= today && (assignment.dueDate < weekStart || assignment.dueDate >= weekEnd || days[index] <= dueDay)
            }
            let schedulingDeadline = assignment.dueDate < now ? Date.distantFuture : assignment.dueDate

            while remaining > 0 {
                let candidates = eligibleDays
                    .filter { dailyStudyMinutes[$0] < maxPerDay }
                    .sorted {
                        if dailyStudyMinutes[$0] != dailyStudyMinutes[$1] {
                            return dailyStudyMinutes[$0] < dailyStudyMinutes[$1]
                        }
                        return $0 < $1
                    }
                var placed = false

                for index in candidates {
                    let day = days[index]
                    let dayStart = calendar.startOfDay(for: day)
                    var searchStart = date(on: day, minuteOfDay: openingMinute, calendar: calendar) ?? dayStart
                    if calendar.isDate(day, inSameDayAs: now), searchStart < now {
                        searchStart = roundedUpToQuarterHour(now, calendar: calendar)
                    }
                    guard let preferredEnd = date(on: day, minuteOfDay: closingMinute, calendar: calendar) else { continue }
                    let availableDailyCapacity = maxPerDay - dailyStudyMinutes[index]
                    let minutes = min(min(sessionLength, remaining), availableDailyCapacity)
                    guard minutes > 0 else { continue }

                    if let slot = freeSlot(
                        from: searchStart,
                        until: preferredEnd,
                        minutes: minutes,
                        busy: busyByDay[index],
                        dueDate: schedulingDeadline,
                        calendar: calendar
                    ) {
                        let block = PlanBlock(
                            title: assignment.title,
                            assignmentID: assignment.id,
                            startAt: slot,
                            durationMinutes: minutes
                        )
                        blocks.append(block)
                        let end = slot.addingTimeInterval(TimeInterval(minutes) * 60)
                        let breakSeconds = TimeInterval(max(0, breakMinutes)) * 60
                        busyByDay[index].append(DateInterval(start: slot, end: end.addingTimeInterval(breakSeconds)))
                        dailyStudyMinutes[index] += minutes
                        totalScheduled += minutes
                        remaining -= minutes
                        placed = true
                        break
                    }
                }

                if !placed { break }
            }
            totalUnscheduled += remaining
        }

        blocks.sort { $0.startAt < $1.startAt }
        return PlanGenerationResult(
            blocks: blocks,
            scheduledStudyMinutes: totalScheduled,
            unscheduledStudyMinutes: totalUnscheduled
        )
    }

    private static func freeSlot(
        from start: Date,
        until end: Date,
        minutes: Int,
        busy: [DateInterval],
        dueDate: Date,
        calendar: Calendar
    ) -> Date? {
        guard start < end else { return nil }
        var candidate = roundedUpToQuarterHour(start, calendar: calendar)
        let duration = TimeInterval(minutes) * 60

        while candidate.addingTimeInterval(duration) <= end && candidate.addingTimeInterval(duration) <= dueDate {
            let interval = DateInterval(start: candidate, end: candidate.addingTimeInterval(duration))
            if !busy.contains(where: { $0.start < interval.end && interval.start < $0.end }) {
                return candidate
            }
            candidate = candidate.addingTimeInterval(15 * 60)
        }
        return nil
    }

    private static func date(on day: Date, minuteOfDay: Int, calendar: Calendar) -> Date? {
        let minute = min(max(0, minuteOfDay), 24 * 60 - 1)
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day)
    }

    private static func roundedUpToQuarterHour(_ date: Date, calendar: Calendar) -> Date {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        let roundedMinutes = ((minutes + 14) / 15) * 15
        if roundedMinutes >= 24 * 60 {
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
        }
        return calendar.date(bySettingHour: roundedMinutes / 60, minute: roundedMinutes % 60, second: 0, of: date) ?? date
    }

    private static func priorityRank(_ priority: AssignmentPriority) -> Int {
        return switch priority {
        case .low: 0
        case .normal: 1
        case .high: 2
        }
    }
}
