import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class MetisStore: ObservableObject {
    @Published private(set) var courses: [Course] = []
    @Published private(set) var assignments: [Assignment] = []
    @Published private(set) var exams: [Exam] = []
    @Published private(set) var gradeScale = GradeScale.standard
    @Published private(set) var studySessions: [StudySession] = []
    @Published private(set) var scheduleCommitments: [ScheduleCommitment] = []
    @Published private(set) var planBlocks: [PlanBlock] = []
    @Published private(set) var plannerPreferences = PlannerPreferences()

    private let fileURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documents.appendingPathComponent("metis-data.json")
        do {
            let data = try Data(contentsOf: fileURL)
            let saved = try JSONDecoder().decode(MetisData.self, from: data)
            courses = saved.courses
            assignments = saved.assignments.sorted { $0.dueDate < $1.dueDate }
            gradeScale = saved.gradeScale
            exams = saved.exams.map { exam in
                var migrated = exam
                let components = Calendar.current.dateComponents([.hour, .minute], from: exam.date)
                if components.hour == 0 && components.minute == 0 {
                    migrated.date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: exam.date) ?? exam.date
                }
                return migrated
            }.sorted { $0.date < $1.date }
            studySessions = saved.studySessions
            scheduleCommitments = saved.scheduleCommitments
            // Hide and remove reserved outing blocks left by older planner versions.
            planBlocks = saved.planBlocks.filter { $0.kind == .study }
            plannerPreferences = saved.plannerPreferences
            if planBlocks.count != saved.planBlocks.count || exams != saved.exams {
                save()
            }
        } catch {
            courses = []
            assignments = []
            gradeScale = .standard
            studySessions = []
            scheduleCommitments = []
            planBlocks = []
            plannerPreferences = PlannerPreferences()
        }
        planBlocks.filter { $0.startAt > .now }
            .forEach { StudyReminderScheduler.schedule(for: $0, preferences: plannerPreferences) }
    }

    var totalStudySeconds: Int { studySessions.reduce(0) { $0 + $1.activeSeconds } }

    func course(for id: UUID) -> Course? { courses.first { $0.id == id } }

    func refreshLocalNotifications() {
        assignments.forEach { ReminderScheduler.schedule(for: $0) }
        planBlocks.filter { $0.startAt > .now }
            .forEach { StudyReminderScheduler.schedule(for: $0, preferences: plannerPreferences) }
    }

    func refreshLocalNotificationsIfAuthorized() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            guard status == .authorized || status == .provisional || status == .ephemeral else { return }
            Task { @MainActor [weak self] in
                self?.refreshLocalNotifications()
            }
        }
    }

    func addCourse(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        courses.append(Course(name: name))
        save()
    }

    func updateCourseName(_ course: Course, name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = courses.firstIndex(where: { $0.id == course.id }) else { return }
        courses[index].name = name
        save()
    }

    func deleteCourse(_ course: Course) {
        let removedAssignmentIDs = Set(assignments.filter { $0.courseID == course.id }.map(\.id))
        let removedExamIDs = Set(exams.filter { $0.courseID == course.id }.map(\.id))
        assignments.filter { $0.courseID == course.id }.forEach { ReminderScheduler.cancel(for: $0.id) }
        planBlocks.filter { block in
            (block.assignmentID.map { removedAssignmentIDs.contains($0) } ?? false)
                || (block.examID.map { removedExamIDs.contains($0) } ?? false)
        }.forEach { StudyReminderScheduler.cancel(for: $0.id) }
        courses.removeAll { $0.id == course.id }
        assignments.removeAll { $0.courseID == course.id }
        exams.removeAll { $0.courseID == course.id }
        planBlocks.removeAll { block in
            if let assignmentID = block.assignmentID, removedAssignmentIDs.contains(assignmentID) { return true }
            if let examID = block.examID, removedExamIDs.contains(examID) { return true }
            return false
        }
        save()
    }

    func updateGradeScale(_ scale: GradeScale) {
        gradeScale = scale
        save()
    }

    func saveAssignment(_ assignment: Assignment) {
        if let index = assignments.firstIndex(where: { $0.id == assignment.id }) {
            assignments[index] = assignment
        } else {
            assignments.append(assignment)
        }
        assignments.sort { $0.dueDate < $1.dueDate }
        save()
        ReminderScheduler.schedule(for: assignment)
    }

    func deleteAssignment(_ assignment: Assignment) {
        ReminderScheduler.cancel(for: assignment.id)
        planBlocks.filter { $0.assignmentID == assignment.id }.forEach { StudyReminderScheduler.cancel(for: $0.id) }
        assignments.removeAll { $0.id == assignment.id }
        planBlocks.removeAll { $0.assignmentID == assignment.id }
        save()
    }

    func saveExam(_ exam: Exam) {
        if let index = exams.firstIndex(where: { $0.id == exam.id }) {
            exams[index] = exam
        } else {
            exams.append(exam)
        }
        exams.sort { $0.date < $1.date }
        save()
    }

    func deleteExam(_ exam: Exam) {
        exams.removeAll { $0.id == exam.id }
        let removedBlocks = planBlocks.filter { $0.examID == exam.id }
        removedBlocks.forEach { StudyReminderScheduler.cancel(for: $0.id) }
        planBlocks.removeAll { $0.examID == exam.id }
        save()
    }

    func saveScheduleCommitment(_ commitment: ScheduleCommitment) {
        if let index = scheduleCommitments.firstIndex(where: { $0.id == commitment.id }) {
            scheduleCommitments[index] = commitment
        } else {
            scheduleCommitments.append(commitment)
        }
        save()
    }

    func deleteScheduleCommitment(_ commitment: ScheduleCommitment) {
        scheduleCommitments.removeAll { $0.id == commitment.id }
        save()
    }

    func replaceCalendarCommitments(in weekStarting: Date, with imported: [ScheduleCommitment]) {
        var calendar = Calendar.current
        calendar.firstWeekday = Calendar.current.firstWeekday
        let start = calendar.dateInterval(of: .weekOfYear, for: weekStarting)?.start ?? calendar.startOfDay(for: weekStarting)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 24 * 60 * 60)
        scheduleCommitments.removeAll { item in
            guard item.source == .calendar, let date = item.specificDate else { return false }
            return date >= start && date < end
        }
        scheduleCommitments.append(contentsOf: imported)
        save()
    }

    func updatePlannerPreferences(_ preferences: PlannerPreferences) {
        plannerPreferences = preferences
        save()
        planBlocks.forEach { StudyReminderScheduler.schedule(for: $0, preferences: preferences) }
    }

    func replacePlanBlocks(in weekStarting: Date, with blocks: [PlanBlock]) {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: weekStarting)?.start ?? calendar.startOfDay(for: weekStarting)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 24 * 60 * 60)
        let replacedBlocks = planBlocks.filter { $0.startAt >= start && $0.startAt < end }
        replacedBlocks.forEach { StudyReminderScheduler.cancel(for: $0.id) }
        planBlocks.removeAll { $0.startAt >= start && $0.startAt < end }
        planBlocks.append(contentsOf: blocks)
        planBlocks.sort { $0.startAt < $1.startAt }
        blocks.forEach { StudyReminderScheduler.schedule(for: $0, preferences: plannerPreferences) }
        save()
    }

    func updatePlanBlock(_ block: PlanBlock) {
        guard let index = planBlocks.firstIndex(where: { $0.id == block.id }) else { return }
        planBlocks[index] = block
        planBlocks.sort { $0.startAt < $1.startAt }
        StudyReminderScheduler.schedule(for: block, preferences: plannerPreferences)
        save()
    }

    func deletePlanBlock(_ block: PlanBlock) {
        StudyReminderScheduler.cancel(for: block.id)
        planBlocks.removeAll { $0.id == block.id }
        save()
    }

    func recordStudySession(seconds: Int, assignmentID: UUID?, planBlockID: UUID? = nil) {
        guard seconds > 0 else { return }
        studySessions.append(StudySession(activeSeconds: seconds, assignmentID: assignmentID, planBlockID: planBlockID))
        if let planBlockID,
           let index = planBlocks.firstIndex(where: { $0.id == planBlockID }),
           creditedStudySeconds(for: planBlockID) >= planBlocks[index].durationMinutes * 60,
           planBlocks[index].status != .completed {
            planBlocks[index].status = .completed
            StudyReminderScheduler.cancel(for: planBlockID)
        }
        save()
    }

    func creditedStudySeconds(for planBlockID: UUID) -> Int {
        studySessions.filter { $0.planBlockID == planBlockID }.reduce(0) { $0 + $1.activeSeconds }
    }

    func updateChecklist(assignmentID: UUID, update: (inout [ChecklistItem]) -> Void) {
        guard let index = assignments.firstIndex(where: { $0.id == assignmentID }) else { return }
        update(&assignments[index].checklist)
        save()
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(MetisData(
                courses: courses,
                assignments: assignments,
                exams: exams,
                gradeScale: gradeScale,
                studySessions: studySessions,
                scheduleCommitments: scheduleCommitments,
                planBlocks: planBlocks,
                plannerPreferences: plannerPreferences
            ))
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Keep the current session usable if local storage is temporarily unavailable.
        }
    }
}

