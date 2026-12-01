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
            .first { percentage >= Double($0.minimumPercentage) }?.letter ?? "—"
    }

    func hasSameCutoffs(as other: GradeScale) -> Bool {
        guard bands.count == other.bands.count else { return false }
        return zip(bands, other.bands).allSatisfy { pair in
            pair.0.letter == pair.1.letter
                && pair.0.minimumPercentage == pair.1.minimumPercentage
        }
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

struct Exam: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var courseID: UUID
    var date: Date
    var durationMinutes = 120
}

struct StudySession: Identifiable, Codable, Equatable {
    var id = UUID()
    var completedAt: Date
    var activeSeconds: Int
    var assignmentID: UUID?
    var planBlockID: UUID?

    init(id: UUID = UUID(), completedAt: Date = .now, activeSeconds: Int, assignmentID: UUID? = nil, planBlockID: UUID? = nil) {
        self.id = id
        self.completedAt = completedAt
        self.activeSeconds = activeSeconds
        self.assignmentID = assignmentID
        self.planBlockID = planBlockID
    }
}

enum CommitmentKind: String, Codable, CaseIterable, Identifiable {
    case classSession = "Class"
    case commitment = "Commitment"
    var id: String { rawValue }
}

enum CommitmentSource: String, Codable {
    case manual
    case calendar
}

/// A recurring weekly block, or a one-off event copied from Calendar.
struct ScheduleCommitment: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var kind: CommitmentKind = .commitment
    /// Calendar weekday numbering: Sunday = 1 ... Saturday = 7.
    var weekday: Int
    var startMinute: Int
    var durationMinutes: Int
    var specificDate: Date?
    var source: CommitmentSource = .manual
    var externalIdentifier: String?

    init(
        id: UUID = UUID(),
        title: String,
        kind: CommitmentKind = .commitment,
        weekday: Int,
        startMinute: Int,
        durationMinutes: Int,
        specificDate: Date? = nil,
        source: CommitmentSource = .manual,
        externalIdentifier: String? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.weekday = weekday
        self.startMinute = startMinute
        self.durationMinutes = durationMinutes
        self.specificDate = specificDate
        self.source = source
        self.externalIdentifier = externalIdentifier
    }
}

enum PlanBlockKind: String, Codable {
    case study
    case outing
}

enum PlanBlockStatus: String, Codable {
    case suggested
    case accepted
    case completed
    case declined
}

struct PlanBlock: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var kind: PlanBlockKind = .study
    var assignmentID: UUID?
    var examID: UUID?
    var startAt: Date
    var durationMinutes: Int
    var status: PlanBlockStatus = .suggested

    init(
        id: UUID = UUID(),
        title: String,
        kind: PlanBlockKind = .study,
        assignmentID: UUID? = nil,
        examID: UUID? = nil,
        startAt: Date,
        durationMinutes: Int,
        status: PlanBlockStatus = .suggested
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.assignmentID = assignmentID
        self.examID = examID
        self.startAt = startAt
        self.durationMinutes = durationMinutes
        self.status = status
    }
}

struct PlannerPreferences: Codable, Equatable {
    var earliestStudyMinute = 16 * 60
    var latestStudyMinute = 21 * 60
    var maximumStudyMinutesPerDay = 120
    var sessionMinutes = 30
    var outingsEnabled = true
    var outingWeekdays = [1, 7]
    var outingStartMinute = 17 * 60
    var outingDurationMinutes = 120
    var studyRemindersEnabled = true
    var studyReminderMinutesBefore = 60

    private enum CodingKeys: String, CodingKey {
        case earliestStudyMinute, latestStudyMinute, maximumStudyMinutesPerDay, sessionMinutes
        case outingsEnabled, outingWeekdays, outingStartMinute, outingDurationMinutes
        case studyRemindersEnabled, studyReminderMinutesBefore
    }

    init(
        earliestStudyMinute: Int = 16 * 60,
        latestStudyMinute: Int = 21 * 60,
        maximumStudyMinutesPerDay: Int = 120,
        sessionMinutes: Int = 30,
        outingsEnabled: Bool = true,
        outingWeekdays: [Int] = [1, 7],
        outingStartMinute: Int = 17 * 60,
        outingDurationMinutes: Int = 120,
        studyRemindersEnabled: Bool = true,
        studyReminderMinutesBefore: Int = 60
    ) {
        self.earliestStudyMinute = earliestStudyMinute
        self.latestStudyMinute = latestStudyMinute
        self.maximumStudyMinutesPerDay = maximumStudyMinutesPerDay
        self.sessionMinutes = sessionMinutes
        self.outingsEnabled = outingsEnabled
        self.outingWeekdays = outingWeekdays
        self.outingStartMinute = outingStartMinute
        self.outingDurationMinutes = outingDurationMinutes
        self.studyRemindersEnabled = studyRemindersEnabled
        self.studyReminderMinutesBefore = studyReminderMinutesBefore
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        earliestStudyMinute = try values.decodeIfPresent(Int.self, forKey: .earliestStudyMinute) ?? 16 * 60
        latestStudyMinute = try values.decodeIfPresent(Int.self, forKey: .latestStudyMinute) ?? 21 * 60
        maximumStudyMinutesPerDay = try values.decodeIfPresent(Int.self, forKey: .maximumStudyMinutesPerDay) ?? 120
        sessionMinutes = try values.decodeIfPresent(Int.self, forKey: .sessionMinutes) ?? 30
        outingsEnabled = try values.decodeIfPresent(Bool.self, forKey: .outingsEnabled) ?? true
        outingWeekdays = try values.decodeIfPresent([Int].self, forKey: .outingWeekdays) ?? [1, 7]
        outingStartMinute = try values.decodeIfPresent(Int.self, forKey: .outingStartMinute) ?? 17 * 60
        outingDurationMinutes = try values.decodeIfPresent(Int.self, forKey: .outingDurationMinutes) ?? 120
        studyRemindersEnabled = try values.decodeIfPresent(Bool.self, forKey: .studyRemindersEnabled) ?? true
        studyReminderMinutesBefore = try values.decodeIfPresent(Int.self, forKey: .studyReminderMinutesBefore) ?? 60
    }
}

struct MetisData: Codable {
    var courses: [Course] = []
    var assignments: [Assignment] = []
    var exams: [Exam] = []
    var gradeScale = GradeScale.standard
    var studySessions: [StudySession] = []
    var scheduleCommitments: [ScheduleCommitment] = []
    var planBlocks: [PlanBlock] = []
    var plannerPreferences = PlannerPreferences()

    private enum CodingKeys: String, CodingKey {
        case courses, assignments, exams, gradeScale, studySessions, scheduleCommitments, planBlocks, plannerPreferences
    }

    init(
        courses: [Course] = [],
        assignments: [Assignment] = [],
        exams: [Exam] = [],
        gradeScale: GradeScale = .standard,
        studySessions: [StudySession] = [],
        scheduleCommitments: [ScheduleCommitment] = [],
        planBlocks: [PlanBlock] = [],
        plannerPreferences: PlannerPreferences = PlannerPreferences()
    ) {
        self.courses = courses
        self.assignments = assignments
        self.exams = exams
        self.gradeScale = gradeScale
        self.studySessions = studySessions
        self.scheduleCommitments = scheduleCommitments
        self.planBlocks = planBlocks
        self.plannerPreferences = plannerPreferences
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        courses = try values.decodeIfPresent([Course].self, forKey: .courses) ?? []
        assignments = try values.decodeIfPresent([Assignment].self, forKey: .assignments) ?? []
        exams = try values.decodeIfPresent([Exam].self, forKey: .exams) ?? []
        gradeScale = try values.decodeIfPresent(GradeScale.self, forKey: .gradeScale)
            ?? courses.first(where: { !$0.gradeScale.hasSameCutoffs(as: .standard) })?.gradeScale
            ?? .standard
        studySessions = try values.decodeIfPresent([StudySession].self, forKey: .studySessions) ?? []
        scheduleCommitments = try values.decodeIfPresent([ScheduleCommitment].self, forKey: .scheduleCommitments) ?? []
        planBlocks = try values.decodeIfPresent([PlanBlock].self, forKey: .planBlocks) ?? []
        plannerPreferences = try values.decodeIfPresent(PlannerPreferences.self, forKey: .plannerPreferences) ?? PlannerPreferences()
    }
}

