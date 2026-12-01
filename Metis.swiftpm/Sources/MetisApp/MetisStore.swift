import Foundation
import SwiftUI

@MainActor
final class MetisStore: ObservableObject {
    @Published private(set) var courses: [Course] = []
    @Published private(set) var assignments: [Assignment] = []
    @Published private(set) var studySessions: [StudySession] = []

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
            studySessions = saved.studySessions
        } catch {
            courses = []
            assignments = []
            studySessions = []
        }
    }

    var totalStudySeconds: Int { studySessions.reduce(0) { $0 + $1.activeSeconds } }

    func course(for id: UUID) -> Course? { courses.first { $0.id == id } }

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
        assignments.filter { $0.courseID == course.id }.forEach { ReminderScheduler.cancel(for: $0.id) }
        courses.removeAll { $0.id == course.id }
        assignments.removeAll { $0.courseID == course.id }
        save()
    }

    func updateGradeScale(courseID: UUID, scale: GradeScale) {
        guard let index = courses.firstIndex(where: { $0.id == courseID }) else { return }
        courses[index].gradeScale = scale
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
        assignments.removeAll { $0.id == assignment.id }
        save()
    }

    func recordStudySession(seconds: Int, assignmentID: UUID?) {
        guard seconds > 0 else { return }
        studySessions.append(StudySession(activeSeconds: seconds, assignmentID: assignmentID))
        save()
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
            let data = try encoder.encode(MetisData(courses: courses, assignments: assignments, studySessions: studySessions))
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Keep the current session usable if local storage is temporarily unavailable.
        }
    }
}
