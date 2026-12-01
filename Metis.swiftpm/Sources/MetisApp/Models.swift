import Foundation

enum AssignmentStatus: String, Codable, CaseIterable, Identifiable {
    case notStarted = "Not started"
    case inProgress = "In progress"
    case submitted = "Submitted"
    case graded = "Graded"
    var id: String { rawValue }
}

enum AssignmentPriority: String, Codable, CaseIterable, Identifiable {
    case low = "Low"
    case normal = "Normal"
    case high = "High"
    var id: String { rawValue }
}

enum GradeEntryFormat: String, Codable, CaseIterable, Identifiable {
    case percentage = "Percentage"
    case fraction = "Fraction"
    case letter = "Letter"
    var id: String { rawValue }

    var placeholder: String {
        switch self {
        case .percentage: "e.g. 85 or 85%"
        case .fraction: "e.g. 17/20"
        case .letter: "e.g. B+"
        }
    }
}

struct Course: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var colorHex = "5278A8"
    var gradeScale = GradeScale.standard

    private enum CodingKeys: String, CodingKey { case id, name, colorHex, gradeScale }

    init(id: UUID = UUID(), name: String, colorHex: String = "5278A8", gradeScale: GradeScale = .standard) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.gradeScale = gradeScale
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try values.decode(String.self, forKey: .name)
        colorHex = try values.decodeIfPresent(String.self, forKey: .colorHex) ?? "5278A8"
        gradeScale = try values.decodeIfPresent(GradeScale.self, forKey: .gradeScale) ?? .standard
    }
}

struct GradeBand: Identifiable, Codable, Equatable {
    var id = UUID()
    var letter: String
    var minimumPercentage: Int
}

struct GradeScale: Codable, Equatable {
    var bands: [GradeBand]

    static var standard: GradeScale {
        GradeScale(bands: [
            GradeBand(letter: "A+", minimumPercentage: 97),
            GradeBand(letter: "A", minimumPercentage: 93),
            GradeBand(letter: "A−", minimumPercentage: 90),
            GradeBand(letter: "B+", minimumPercentage: 87),
            GradeBand(letter: "B", minimumPercentage: 83),
            GradeBand(letter: "B−", minimumPercentage: 80),
            GradeBand(letter: "C+", minimumPercentage: 77),
            GradeBand(letter: "C", minimumPercentage: 73),
            GradeBand(letter: "C−", minimumPercentage: 70),
            GradeBand(letter: "D+", minimumPercentage: 67),
            GradeBand(letter: "D", minimumPercentage: 63),
            GradeBand(letter: "D−", minimumPercentage: 60),
            GradeBand(letter: "F", minimumPercentage: 0)
        ])
    }

    func letter(for percentage: Double) -> String {
        bands.sorted { $0.minimumPercentage > $1.minimumPercentage }
            .first { percentage >= Double($0.minimumPercentage) }?.letter ?? "F"
    }

    func representativePercentage(for rawLetter: String) -> Double? {
        let key = rawLetter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().replacingOccurrences(of: "-", with: "−")
        let ordered = bands.sorted { $0.minimumPercentage > $1.minimumPercentage }
        guard let index = ordered.firstIndex(where: { $0.letter.uppercased().replacingOccurrences(of: "-", with: "−") == key }) else { return nil }
        let lowerBound = Double(ordered[index].minimumPercentage)
        let upperBound = index == 0 ? 100.0 : Double(ordered[index - 1].minimumPercentage - 1)
        return (lowerBound + max(lowerBound, upperBound)) / 2
    }
}

struct GradeRecord: Codable, Equatable {
    var enteredValue: String
    var format: GradeEntryFormat
    var percentage: Double

    func summary(using scale: GradeScale) -> String {
        "\(scale.letter(for: percentage)) · \(percentage.formatted(.number.precision(.fractionLength(0...1))))%"
    }

    static func parse(_ raw: String, format: GradeEntryFormat, scale: GradeScale) -> GradeRecord? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        let score: Double
        switch format {
        case .percentage:
            guard let parsed = Double(value.replacingOccurrences(of: "%", with: "")), (0...100).contains(parsed) else { return nil }
            score = parsed
        case .fraction:
            let parts = value.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let earned = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                  let total = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                  earned >= 0, total > 0, earned <= total else { return nil }
            score = earned / total * 100
        case .letter:
            guard let parsed = scale.representativePercentage(for: value) else { return nil }
            score = parsed
        }
        return GradeRecord(enteredValue: value, format: format, percentage: score)
    }
}

struct ChecklistItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var notes = ""
    var isComplete = false
}

struct Assignment: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var courseID: UUID
    var dueDate: Date
    var priority: AssignmentPriority = .normal
    var estimatedMinutes = 60
    var status: AssignmentStatus = .notStarted
    var grade: GradeRecord?
    var checklist: [ChecklistItem] = []
    var reminderOffsetsMinutes: [Int]? = [360, 60]
    var customReminderDate: Date?

    var effectiveReminderOffsetsMinutes: [Int] {
        reminderOffsetsMinutes ?? [360, 60]
    }
}

struct StudySession: Identifiable, Codable, Equatable {
    var id = UUID()
    var completedAt: Date
    var activeSeconds: Int
    var assignmentID: UUID?

    init(id: UUID = UUID(), completedAt: Date = .now, activeSeconds: Int, assignmentID: UUID? = nil) {
        self.id = id
        self.completedAt = completedAt
        self.activeSeconds = activeSeconds
        self.assignmentID = assignmentID
    }
}

struct MetisData: Codable {
    var courses: [Course] = []
    var assignments: [Assignment] = []
    var studySessions: [StudySession] = []

    private enum CodingKeys: String, CodingKey { case courses, assignments, studySessions }

    init(courses: [Course] = [], assignments: [Assignment] = [], studySessions: [StudySession] = []) {
        self.courses = courses
        self.assignments = assignments
        self.studySessions = studySessions
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        courses = try values.decodeIfPresent([Course].self, forKey: .courses) ?? []
        assignments = try values.decodeIfPresent([Assignment].self, forKey: .assignments) ?? []
        studySessions = try values.decodeIfPresent([StudySession].self, forKey: .studySessions) ?? []
    }
}
