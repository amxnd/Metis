import Foundation

struct PlanGenerationResult {
    var blocks: [PlanBlock]
    var scheduledStudyMinutes: Int
    var unscheduledStudyMinutes: Int
}

/// A deterministic, on-device scheduler. It places assignment and exam preparation
/// into the student's free windows around classes and commitments.
enum StudyPlanner {
    private struct StudyWork {
        var title: String
        var assignmentID: UUID?
        var examID: UUID?
        var dueAt: Date
        var dueDay: Date
        var priorityRank: Int
        var minutes: Int
    }

    static func generate(
        weekContaining referenceDate: Date,
        assignments: [Assignment],
        exams: [Exam] = [],
        existingPlanBlocks: [PlanBlock] = [],
        commitments: [ScheduleCommitment],
        preferences: PlannerPreferences,
        breakMinutes: Int = 10,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PlanGenerationResult {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: referenceDate)?.start ?? calendar.startOfDay(for: referenceDate)
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        guard days.count == 7 else { return PlanGenerationResult(blocks: [], scheduledStudyMinutes: 0, unscheduledStudyMinutes: 0) }

        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart.addingTimeInterval(7 * 24 * 60 * 60)
        let horizonEnd = calendar.date(byAdding: .day, value: 7, to: weekEnd) ?? weekEnd.addingTimeInterval(7 * 24 * 60 * 60)
        var work: [StudyWork] = []
        let sessionLength = max(15, preferences.sessionMinutes)

        for assignment in assignments where assignment.status == .notStarted || assignment.status == .inProgress {
            guard assignment.dueDate <= horizonEnd else { continue }
            let workload: Int
            if assignment.dueDate < weekEnd {
                workload = max(0, assignment.estimatedMinutes)
            } else {
                // Give work due next week a useful first step without filling this
                // whole week with every distant deadline.
                workload = min(max(0, assignment.estimatedMinutes), max(sessionLength, assignment.estimatedMinutes / 2))
            }
            if workload > 0 {
                work.append(StudyWork(
                    title: assignment.title,
                    assignmentID: assignment.id,
                    examID: nil,
                    dueAt: assignment.dueDate,
                    dueDay: calendar.startOfDay(for: assignment.dueDate),
                    priorityRank: priorityRank(assignment.priority),
                    minutes: workload
                ))
            }
        }

        for exam in exams {
            let examDay = calendar.startOfDay(for: exam.date)
            guard examDay > calendar.startOfDay(for: now), examDay < horizonEnd else { continue }
            let alreadyAllocated = existingPlanBlocks
                .filter { $0.examID == exam.id && $0.status != .declined && !($0.startAt >= weekStart && $0.startAt < weekEnd) }
                .reduce(0) { $0 + $1.durationMinutes }
            let remaining = max(0, 300 - alreadyAllocated)
            guard remaining > 0 else { continue }
            work.append(StudyWork(
                title: "Prepare for \(exam.title)",
                assignmentID: nil,
                examID: exam.id,
                dueAt: examDay,
                dueDay: examDay,
                priorityRank: 1,
                minutes: remaining
            ))
        }

        work.sort {
            if $0.dueAt != $1.dueAt { return $0.dueAt < $1.dueAt }
            return $0.priorityRank > $1.priorityRank
        }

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

        var totalScheduled = 0
        var totalUnscheduled = 0
        let maxPerDay = max(0, preferences.maximumStudyMinutesPerDay)
        let openingMinute = min(max(0, preferences.earliestStudyMinute), 23 * 60 + 45)
        let closingMinute = min(max(openingMinute, preferences.latestStudyMinute), 24 * 60)
        let today = calendar.startOfDay(for: now)

        for item in work {
            var remaining = item.minutes
            let eligibleDays = days.indices.filter { index in
                days[index] >= today && (item.dueDay < weekStart || item.dueDay >= weekEnd || days[index] <= item.dueDay)
            }
            let schedulingDeadline = item.dueAt < now ? Date.distantFuture : item.dueAt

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
                        blocks.append(PlanBlock(
                            title: item.title,
                            assignmentID: item.assignmentID,
                            examID: item.examID,
                            startAt: slot,
                            durationMinutes: minutes
                        ))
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
        return PlanGenerationResult(blocks: blocks, scheduledStudyMinutes: totalScheduled, unscheduledStudyMinutes: totalUnscheduled)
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
            if !busy.contains(where: { $0.start < interval.end && interval.start < $0.end }) { return candidate }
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
