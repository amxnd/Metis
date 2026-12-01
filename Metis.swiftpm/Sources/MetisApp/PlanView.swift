import SwiftUI
import UIKit

struct PlanView: View {
    @EnvironmentObject private var store: MetisStore
    @AppStorage("metis.breakMinutes") private var breakMinutes = 10
    @State private var weekCursor = Date.now
    @State private var selectedDay = Date.now
    @State private var activeSheet: PlanSheet?
    @State private var showingReplaceConfirmation = false
    @State private var isImportingCalendar = false
    @State private var plannerMessage: String?
    @State private var showingMessage = false

    private let calendar = Calendar.current

    private var weekStart: Date {
        calendar.dateInterval(of: .weekOfYear, for: weekCursor)?.start ?? calendar.startOfDay(for: weekCursor)
    }

    private var weekDays: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    private var upcomingWork: [PlanUpcomingItem] {
        let assignments = store.assignments
            .filter { $0.dueDate >= .now && $0.status != .submitted && $0.status != .graded }
            .map(PlanUpcomingItem.assignment)
        let exams = store.exams
            .filter { $0.date >= .now }
            .map(PlanUpcomingItem.exam)
        return (assignments + exams).sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            if lhs.priorityRank != rhs.priorityRank { return lhs.priorityRank < rhs.priorityRank }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private var thisWeeksBlocks: [PlanBlock] {
        guard let end = calendar.date(byAdding: .day, value: 7, to: weekStart) else { return [] }
        return store.planBlocks.filter { $0.startAt >= weekStart && $0.startAt < end }
    }

    private var dayStudyMinutes: Int {
        thisWeeksBlocks.filter {
            calendar.isDate($0.startAt, inSameDayAs: selectedDay) && $0.kind == .study && $0.status != .declined
        }.reduce(0) { $0 + $1.durationMinutes }
    }

    private var agendaEntries: [PlanAgendaEntry] {
        var entries: [PlanAgendaEntry] = []
        for commitment in store.scheduleCommitments {
            let start: Date?
            if let specificDate = commitment.specificDate {
                start = calendar.isDate(specificDate, inSameDayAs: selectedDay) ? specificDate : nil
            } else if calendar.component(.weekday, from: selectedDay) == commitment.weekday {
                start = calendar.date(bySettingHour: commitment.startMinute / 60, minute: commitment.startMinute % 60, second: 0, of: selectedDay)
            } else {
                start = nil
            }
            if let start {
                entries.append(PlanAgendaEntry(commitment: commitment, startAt: start))
            }
        }
        for assignment in store.assignments where calendar.isDate(assignment.dueDate, inSameDayAs: selectedDay) {
            entries.append(PlanAgendaEntry(assignment: assignment))
        }
        for exam in store.exams where calendar.isDate(exam.date, inSameDayAs: selectedDay) {
            entries.append(PlanAgendaEntry(exam: exam))
        }
        entries.append(contentsOf: thisWeeksBlocks
            .filter { calendar.isDate($0.startAt, inSameDayAs: selectedDay) }
            .map { PlanAgendaEntry(block: $0) })
        return entries.sorted { $0.startAt < $1.startAt }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    introCard
                    weekPicker
                    dayStrip
                    planActions
                    if let plannerMessage {
                        Label(plannerMessage, systemImage: "sparkles")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(MetisStyle.blue)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    upcomingWorkSection
                    agenda
                }
                .padding(17)
            }
            .background(MetisStyle.canvas.ignoresSafeArea())
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Import Calendar events", systemImage: "calendar.badge.plus", action: importCalendar)
                        Button("Study preferences", systemImage: "slider.horizontal.3") { activeSheet = .preferences }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Plan options")
                }
            }
            .confirmationDialog("Replace this week's plan?", isPresented: $showingReplaceConfirmation, titleVisibility: .visible) {
                Button("Generate a new plan", role: .destructive, action: generatePlan)
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Your current study suggestions for this week will be replaced. Classes, commitments, and assignment due dates will stay.")
            }
            .alert("Plan", isPresented: $showingMessage) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(plannerMessage ?? "")
            }
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .newCommitment(let weekday):
                    ScheduleCommitmentEditorView(initialWeekday: weekday, onSave: { store.saveScheduleCommitment($0) })
                case .editCommitment(let commitment):
                    ScheduleCommitmentEditorView(
                        item: commitment,
                        onSave: { store.saveScheduleCommitment($0) },
                        onDelete: { _ in store.deleteScheduleCommitment(commitment) }
                    )
                case .editBlock(let block):
                    PlanBlockEditorView(block: block, onSave: { store.updatePlanBlock($0) }, onDelete: { store.deletePlanBlock(block) })
                case .preferences:
                    PlannerPreferencesView(preferences: store.plannerPreferences) { store.updatePlannerPreferences($0) }
                }
            }
        }
        .tint(MetisStyle.blue)
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(.white.opacity(0.9))
                Text("A week that fits your life")
                    .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            }
            Text("Metis fits assignment and exam study around your classes and commitments. Adjust suggestions yourself when plans change.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.84))
            Text("Built on your device. Edit, keep, or pass on every suggestion.")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.75))
        }
        .padding(17).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [MetisStyle.navy, MetisStyle.heroBlue], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var weekPicker: some View {
        HStack {
            Button { shiftWeek(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                .buttonStyle(.plain).accessibilityLabel("Previous week")
            Spacer()
            VStack(spacing: 2) {
                Text(weekStart.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                if let lastDay = calendar.date(byAdding: .day, value: 6, to: weekStart) {
                    Text("\(weekStart.formatted(.dateTime.month(.abbreviated).day())) – \(lastDay.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(MetisStyle.muted)
                }
            }
            Spacer()
            Button { shiftWeek(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                .buttonStyle(.plain).accessibilityLabel("Next week")
        }
        .padding(.horizontal, 5)
    }

    private var dayStrip: some View {
        HStack(spacing: 6) {
            ForEach(weekDays, id: \.self) { day in
                let selected = calendar.isDate(day, inSameDayAs: selectedDay)
                Button { selectedDay = day } label: {
                    VStack(spacing: 5) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 10, weight: .semibold))
                        Text(day.formatted(.dateTime.day()))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        let minutes = thisWeeksBlocks.filter {
                            calendar.isDate($0.startAt, inSameDayAs: day) && $0.kind == .study && $0.status != .declined
                        }.reduce(0) { $0 + $1.durationMinutes }
                        HStack(spacing: 3) {
                            Text(compactMinutes(minutes))
                            if store.assignments.contains(where: { calendar.isDate($0.dueDate, inSameDayAs: day) }) {
                                Image(systemName: "doc.text.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(selected ? .white : MetisStyle.red)
                            }
                            if store.exams.contains(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
                                Image(systemName: "text.book.closed.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(selected ? .white : MetisStyle.red)
                            }
                        }
                        .font(.system(size: 9, weight: .medium)).lineLimit(1)
                    }
                    .foregroundStyle(selected ? .white : MetisStyle.muted)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(selected ? MetisStyle.navy : MetisStyle.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(selected ? MetisStyle.navy : MetisStyle.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            }
        }
    }

    private var planActions: some View {
        VStack(spacing: 9) {
            Button {
                if thisWeeksBlocks.isEmpty { generatePlan() }
                else { showingReplaceConfirmation = true }
            } label: {
                Label(thisWeeksBlocks.isEmpty ? "Create my week" : "Refresh suggestions", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(MetisStyle.blue, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .foregroundStyle(Color(uiColor: .systemBackground))
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Button(action: importCalendar) {
                    Label(isImportingCalendar ? "Importing…" : "Import calendar", systemImage: "calendar.badge.plus")
                }
                .disabled(isImportingCalendar)
                .buttonStyle(PlanSecondaryButtonStyle())
                Button { activeSheet = .newCommitment(calendar.component(.weekday, from: selectedDay)) } label: {
                    Label("Add routine", systemImage: "plus")
                }
                .buttonStyle(PlanSecondaryButtonStyle())
            }
        }
    }

    private var agenda: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedDay.formatted(.dateTime.weekday(.wide)))
                        .font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                    Text(dayStudyMinutes == 0 ? "No study time planned" : "\(dayStudyMinutes) min of suggested study time")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(MetisStyle.muted)
                }
                Spacer()
                Button { activeSheet = .preferences } label: {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Edit study preferences")
            }

            if agendaEntries.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("A little open space.").font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                    Text("Add a class or commitment, import a calendar, or create a study plan for this week.")
                        .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                }
                .padding(15).frame(maxWidth: .infinity, alignment: .leading)
                .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            } else {
                VStack(spacing: 0) {
                    ForEach(agendaEntries) { entry in
                        PlanAgendaRow(
                            entry: entry,
                            onEditCommitment: { activeSheet = .editCommitment($0) },
                            onDeleteCommitment: { store.deleteScheduleCommitment($0) },
                            onEditBlock: { activeSheet = .editBlock($0) },
                            onUpdateBlock: { store.updatePlanBlock($0) },
                            onDeleteBlock: { store.deletePlanBlock($0) }
                        )
                        if entry.id != agendaEntries.last?.id { Divider().padding(.leading, 52) }
                    }
                }
                .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(MetisStyle.border, lineWidth: 1))
            }

            Text("Only active focus time from the Study timer is added to your study total.")
                .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
        }
    }

    @ViewBuilder private var upcomingWorkSection: some View {
        if !upcomingWork.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Upcoming deadlines", systemImage: "calendar.badge.clock")
                    .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                ForEach(upcomingWork.prefix(5)) { item in
                    Button {
                        weekCursor = item.date
                        selectedDay = item.date
                        plannerMessage = nil
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.isExam ? "text.book.closed.fill" : "doc.text.fill")
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(item.isExam ? MetisStyle.red : MetisStyle.blue)
                                .frame(width: 32, height: 32)
                                .background((item.isExam ? MetisStyle.red : MetisStyle.blue).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                                Text(store.course(for: item.courseID)?.name ?? "Module")
                                    .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(item.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                                Text(item.subtitle).font(.system(size: 9)).foregroundStyle(MetisStyle.muted)
                            }
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(MetisStyle.muted)
                        }
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show \(item.title) in the Plan on \(item.date.formatted(date: .complete, time: .shortened))")
                }
            }
        }
    }

    private func compactMinutes(_ minutes: Int) -> String {
        guard minutes > 0 else { return "·" }
        guard minutes >= 60 else { return "\(minutes)m" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours)h" : "\(hours)h\(remainder)"
    }

    private func shiftWeek(_ amount: Int) {
        let selectedOffset = calendar.dateComponents([.day], from: weekStart, to: selectedDay).day ?? 0
        guard let newCursor = calendar.date(byAdding: .weekOfYear, value: amount, to: weekCursor) else { return }
        weekCursor = newCursor
        let newStart = calendar.dateInterval(of: .weekOfYear, for: newCursor)?.start ?? calendar.startOfDay(for: newCursor)
        selectedDay = calendar.date(byAdding: .day, value: selectedOffset, to: newStart) ?? newStart
        plannerMessage = nil
    }

    private func generatePlan() {
        let result = StudyPlanner.generate(
            weekContaining: weekCursor,
            assignments: store.assignments,
            exams: store.exams,
            existingPlanBlocks: store.planBlocks,
            commitments: store.scheduleCommitments,
            preferences: store.plannerPreferences,
            breakMinutes: breakMinutes
        )
        store.replacePlanBlocks(in: weekCursor, with: result.blocks)
        let studyCount = result.blocks.filter { $0.kind == .study }.count
        var message = "Created \(studyCount) study suggestion\(studyCount == 1 ? "" : "s"). You can keep, move, or pass on each one."
        if result.unscheduledStudyMinutes > 0 {
            message += " \(result.unscheduledStudyMinutes) min of assignment and exam preparation did not fit; try adding more free time or extending your study hours."
        } else if result.scheduledStudyMinutes == 0 {
            let endOfHorizon = calendar.date(byAdding: .day, value: 14, to: weekStart) ?? weekStart
            let hasUpcomingWork = store.assignments.contains {
                ($0.status == .notStarted || $0.status == .inProgress) && $0.dueDate <= endOfHorizon
            } || store.exams.contains { $0.date >= calendar.startOfDay(for: .now) && $0.date <= endOfHorizon }
            message = hasUpcomingWork
                ? "No study sessions fit your current free time. Adjust your study window or daily limit, then refresh the suggestions."
                : "No open assignments or exams are close to this week. Add deadlines or adjust your routine when you're ready."
        }
        plannerMessage = message
        showingMessage = true
    }

    private func importCalendar() {
        guard !isImportingCalendar else { return }
        isImportingCalendar = true
        Task {
            do {
                let imported = try await CalendarImportService.importEvents(forWeekContaining: weekCursor)
                store.replaceCalendarCommitments(in: weekCursor, with: imported)
                plannerMessage = imported.isEmpty
                    ? "No timed events found for this week. You can add classes and commitments manually."
                    : "Imported \(imported.count) calendar event\(imported.count == 1 ? "" : "s") for this week. They are saved in Metis so the plan works offline."
                showingMessage = true
            } catch {
                plannerMessage = error.localizedDescription
                showingMessage = true
            }
            isImportingCalendar = false
        }
    }
}

private enum PlanUpcomingItem: Identifiable {
    case assignment(Assignment)
    case exam(Exam)

    var id: String {
        switch self {
        case .assignment(let assignment): "assignment-\(assignment.id.uuidString)"
        case .exam(let exam): "exam-\(exam.id.uuidString)"
        }
    }

    var title: String {
        switch self {
        case .assignment(let assignment): assignment.title
        case .exam(let exam): exam.title
        }
    }

    var courseID: UUID {
        switch self {
        case .assignment(let assignment): assignment.courseID
        case .exam(let exam): exam.courseID
        }
    }

    var date: Date {
        switch self {
        case .assignment(let assignment): assignment.dueDate
        case .exam(let exam): exam.date
        }
    }

    var priorityRank: Int {
        switch self {
        case .assignment(let assignment):
            switch assignment.priority {
            case .high: 0
            case .normal: 1
            case .low: 2
            }
        case .exam: 1
        }
    }

    var isExam: Bool {
        if case .exam = self { return true }
        return false
    }

    var subtitle: String {
        switch self {
        case .assignment(let assignment): assignment.estimatedMinutes.formattedMinutes
        case .exam(let exam): exam.durationMinutes.formattedMinutes
        }
    }
}

private struct PlanSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .frame(maxWidth: .infinity).padding(.vertical, 11)
            .foregroundStyle(MetisStyle.blue)
            .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(MetisStyle.border, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private enum PlanSheet: Identifiable {
    case newCommitment(Int)
    case editCommitment(ScheduleCommitment)
    case editBlock(PlanBlock)
    case preferences

    var id: String {
        return switch self {
        case .newCommitment(let weekday): "new-\(weekday)"
        case .editCommitment(let item): "commitment-\(item.id)"
        case .editBlock(let block): "block-\(block.id)"
        case .preferences: "preferences"
        }
    }
}

private struct PlanAgendaEntry: Identifiable {
    enum Content {
        case commitment(ScheduleCommitment)
        case assignment(Assignment)
        case exam(Exam)
        case block(PlanBlock)
    }

    let id: String
    let startAt: Date
    let content: Content

    init(commitment: ScheduleCommitment, startAt: Date) {
        id = "commitment-\(commitment.id)-\(startAt.timeIntervalSince1970)"
        self.startAt = startAt
        content = .commitment(commitment)
    }

    init(block: PlanBlock) {
        id = "block-\(block.id)"
        startAt = block.startAt
        content = .block(block)
    }

    init(assignment: Assignment) {
        id = "assignment-\(assignment.id)"
        startAt = assignment.dueDate
        content = .assignment(assignment)
    }

    init(exam: Exam) {
        id = "exam-\(exam.id)"
        startAt = exam.date
        content = .exam(exam)
    }
}

private struct PlanAgendaRow: View {
    @EnvironmentObject private var store: MetisStore
    let entry: PlanAgendaEntry
    let onEditCommitment: (ScheduleCommitment) -> Void
    let onDeleteCommitment: (ScheduleCommitment) -> Void
    let onEditBlock: (PlanBlock) -> Void
    let onUpdateBlock: (PlanBlock) -> Void
    let onDeleteBlock: (PlanBlock) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 3) {
                if case .exam = entry.content {
                    Text(entry.startAt.formatted(.dateTime.hour().minute()))
                        .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(MetisStyle.red)
                        .lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Text(entry.startAt.formatted(.dateTime.hour().minute()))
                        .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                if case .commitment(let item) = entry.content {
                    Text(item.durationMinutes.formattedMinutes)
                        .font(.system(size: 9)).foregroundStyle(MetisStyle.muted)
                } else if case .block(let block) = entry.content {
                    Text(block.durationMinutes.formattedMinutes)
                        .font(.system(size: 9)).foregroundStyle(MetisStyle.muted)
                } else if case .exam(let exam) = entry.content {
                    Text(exam.durationMinutes.formattedMinutes)
                        .font(.system(size: 9)).foregroundStyle(MetisStyle.muted)
                } else if case .assignment = entry.content {
                    Text("DUE").font(.system(size: 8, weight: .bold)).foregroundStyle(MetisStyle.red)
                }
            }
            .foregroundStyle(MetisStyle.muted).frame(width: 58, alignment: .leading)
            Rectangle().fill(MetisStyle.border).frame(width: 2)
            content
            Spacer(minLength: 2)
            controls
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .frame(minHeight: 58, alignment: .top)
    }

    @ViewBuilder private var content: some View {
        switch entry.content {
        case .commitment(let item):
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                HStack(spacing: 5) {
                    Image(systemName: item.source == .calendar ? "calendar" : (item.kind == .classSession ? "building.2" : "clock"))
                    Text(item.source == .calendar ? "Calendar" : item.kind.rawValue)
                }
                .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
            }
        case .assignment(let assignment):
            VStack(alignment: .leading, spacing: 4) {
                Text(assignment.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                Text("Assignment due · \(store.course(for: assignment.courseID)?.name ?? "Module")")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.blue)
                Text("\(assignment.status.rawValue) · \(assignment.priority.rawValue) priority")
                    .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
            }
        case .exam(let exam):
            VStack(alignment: .leading, spacing: 4) {
                Text(exam.title).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                Text("Exam · \(store.course(for: exam.courseID)?.name ?? "Module")")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.red)
                Text("Metis targets five hours of preparation")
                    .font(.system(size: 10)).foregroundStyle(MetisStyle.muted)
            }
        case .block(let block):
            VStack(alignment: .leading, spacing: 3) {
                Text("[Study] \(block.title)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(block.status == .declined ? MetisStyle.muted : MetisStyle.ink)
                    .strikethrough(block.status == .declined)
                if let assignmentID = block.assignmentID,
                   let assignment = store.assignments.first(where: { $0.id == assignmentID }) {
                    Text(store.course(for: assignment.courseID)?.name ?? "Assignment")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
                } else if let examID = block.examID,
                          let exam = store.exams.first(where: { $0.id == examID }) {
                    Text(store.course(for: exam.courseID)?.name ?? "Exam")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
                } else {
                    Text(statusLabel(block.status)).font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
                }
            }
        }
    }

    @ViewBuilder private var controls: some View {
        switch entry.content {
        case .commitment(let item):
            Menu {
                Button("Edit in Metis", systemImage: "pencil") { onEditCommitment(item) }
                Button("Remove from Metis", systemImage: "trash", role: .destructive) { onDeleteCommitment(item) }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).foregroundStyle(MetisStyle.muted).frame(width: 28, height: 32)
            }
            .accessibilityLabel("Edit or remove \(item.title)")
        case .assignment(let assignment):
            NavigationLink {
                AssignmentDetailView(assignmentID: assignment.id)
            } label: {
                Image(systemName: "arrow.up.right.circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(MetisStyle.blue)
                    .frame(width: 28, height: 32)
            }
            .accessibilityLabel("Open assignment details")
        case .exam(let exam):
            NavigationLink {
                ExamEditorView(exam: exam)
            } label: {
                Image(systemName: "arrow.up.right.circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(MetisStyle.blue)
                    .frame(width: 28, height: 32)
            }
            .accessibilityLabel("Edit exam details")
        case .block(let block):
            Menu {
                if block.status == .suggested {
                    Button("Keep this session", systemImage: "checkmark") { changeStatus(block, to: .accepted) }
                }
                if block.status == .accepted {
                    Button("Mark completed", systemImage: "checkmark.circle") { changeStatus(block, to: .completed) }
                }
                if block.status == .completed || block.status == .declined {
                    Button("Restore suggestion", systemImage: "arrow.uturn.backward") { changeStatus(block, to: .suggested) }
                }
                Button("Edit or reschedule", systemImage: "pencil") { onEditBlock(block) }
                if block.status != .declined {
                    Button("Pass on this session", systemImage: "xmark", role: .destructive) { changeStatus(block, to: .declined) }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).foregroundStyle(MetisStyle.muted).frame(width: 28, height: 32)
            }
            .accessibilityLabel("Edit study suggestion")
        }
    }

    private func changeStatus(_ block: PlanBlock, to status: PlanBlockStatus) {
        var changed = block
        changed.status = status
        onUpdateBlock(changed)
    }

    private func statusLabel(_ status: PlanBlockStatus) -> String {
        return switch status {
        case .suggested: "Suggested · choose to keep or edit"
        case .accepted: "In your plan"
        case .completed: "Completed"
        case .declined: "Passed · tap to restore"
        }
    }
}

private struct ScheduleCommitmentEditorView: View {
    @Environment(\.dismiss) private var dismiss
    private let original: ScheduleCommitment?
    private let onSave: (ScheduleCommitment) -> Void
    private let onDelete: ((ScheduleCommitment) -> Void)?
    @State private var title: String
    @State private var kind: CommitmentKind
    @State private var weekday: Int
    @State private var isOneTime: Bool
    @State private var specificDate: Date
    @State private var time: Date
    @State private var durationMinutes: Int

    init(item: ScheduleCommitment? = nil, initialWeekday: Int = 2, onSave: @escaping (ScheduleCommitment) -> Void, onDelete: ((ScheduleCommitment) -> Void)? = nil) {
        original = item
        self.onSave = onSave
        self.onDelete = onDelete
        _title = State(initialValue: item?.title ?? "")
        _kind = State(initialValue: item?.kind ?? .classSession)
        _weekday = State(initialValue: item?.weekday ?? initialWeekday)
        _isOneTime = State(initialValue: item?.specificDate != nil)
        _specificDate = State(initialValue: item?.specificDate ?? .now)
        let minute = item?.specificDate.map { Calendar.current.component(.hour, from: $0) * 60 + Calendar.current.component(.minute, from: $0) } ?? item?.startMinute ?? 9 * 60
        _time = State(initialValue: Self.date(forMinute: minute))
        _durationMinutes = State(initialValue: item?.durationMinutes ?? 60)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(original?.source == .calendar ? "Calendar event copy" : "Routine") {
                    TextField("Class or commitment", text: $title)
                    Picker("Type", selection: $kind) {
                        ForEach(CommitmentKind.allCases) { commitmentKind in
                            Text(commitmentKind.rawValue).tag(commitmentKind)
                        }
                    }
                    if original?.source == .calendar {
                        DatePicker("Date", selection: $specificDate, displayedComponents: .date)
                    } else {
                        Toggle("One-time event", isOn: $isOneTime)
                        if isOneTime {
                            DatePicker("Date", selection: $specificDate, displayedComponents: .date)
                        } else {
                            Picker("Repeats", selection: $weekday) {
                                ForEach(1...7, id: \.self) { value in Text(Self.weekdayName(value)).tag(value) }
                            }
                        }
                    }
                    DatePicker("Starts", selection: $time, displayedComponents: .hourAndMinute)
                    Stepper(value: $durationMinutes, in: 15...600, step: 15) {
                        HStack { Text("Length"); Spacer(); Text(durationMinutes.formattedMinutes).foregroundStyle(MetisStyle.muted) }
                    }
                }
                Section {
                    Text(original?.source == .calendar
                         ? "This edits the copy inside Metis. It does not change your Apple Calendar event."
                         : "This weekly block helps Metis find free time for study suggestions.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }
                if let original, let onDelete {
                    Section {
                        Button("Remove from Metis", role: .destructive) {
                            onDelete(original)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(original == nil ? "Add to routine" : "Edit routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .buttonStyle(.automatic)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        let minute = Calendar.current.component(.hour, from: time) * 60 + Calendar.current.component(.minute, from: time)
        var item = original ?? ScheduleCommitment(title: title, weekday: weekday, startMinute: minute, durationMinutes: durationMinutes)
        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.kind = kind
        item.durationMinutes = durationMinutes
        item.startMinute = minute
        if isOneTime || item.source == .calendar {
            let day = specificDate
            item.specificDate = Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day)
            item.weekday = Calendar.current.component(.weekday, from: day)
        } else {
            item.specificDate = nil
            item.weekday = weekday
        }
        onSave(item)
        dismiss()
    }

    private static func date(forMinute minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
    }

    private static func weekdayName(_ value: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        return (1...7).contains(value) ? symbols[value - 1] : "Day"
    }
}

private struct PlanBlockEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let block: PlanBlock
    let onSave: (PlanBlock) -> Void
    let onDelete: () -> Void
    @State private var title: String
    @State private var startAt: Date
    @State private var durationMinutes: Int

    init(block: PlanBlock, onSave: @escaping (PlanBlock) -> Void, onDelete: @escaping () -> Void) {
        self.block = block
        self.onSave = onSave
        self.onDelete = onDelete
        _title = State(initialValue: block.title)
        _startAt = State(initialValue: block.startAt)
        _durationMinutes = State(initialValue: block.durationMinutes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Study session") {
                    TextField("Assignment", text: $title)
                    DatePicker("Starts", selection: $startAt, displayedComponents: [.date, .hourAndMinute])
                    Stepper(value: $durationMinutes, in: 15...360, step: 15) {
                        HStack { Text("Length"); Spacer(); Text(durationMinutes.formattedMinutes).foregroundStyle(MetisStyle.muted) }
                    }
                }
                Section {
                    Text("Keeping this suggestion does not add study time by itself. The Study timer records active time.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }
                Section {
                    Button("Remove this session", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }
            }
            .navigationTitle("Edit suggestion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var edited = block
                        edited.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        edited.startAt = startAt
                        edited.durationMinutes = durationMinutes
                        if edited.status == .suggested { edited.status = .accepted }
                        onSave(edited)
                        dismiss()
                    }
                    .buttonStyle(.automatic)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct PlannerPreferencesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var preferences: PlannerPreferences
    @State private var earliest: Date
    @State private var latest: Date
    let onSave: (PlannerPreferences) -> Void

    init(preferences: PlannerPreferences, onSave: @escaping (PlannerPreferences) -> Void) {
        _preferences = State(initialValue: preferences)
        _earliest = State(initialValue: Self.date(forMinute: preferences.earliestStudyMinute))
        _latest = State(initialValue: Self.date(forMinute: preferences.latestStudyMinute))
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Study windows") {
                    DatePicker("Start no earlier than", selection: $earliest, displayedComponents: .hourAndMinute)
                    DatePicker("Finish by", selection: $latest, displayedComponents: .hourAndMinute)
                    Stepper(value: $preferences.maximumStudyMinutesPerDay, in: 30...480, step: 30) {
                        HStack { Text("Study limit per day"); Spacer(); Text(preferences.maximumStudyMinutesPerDay.formattedMinutes).foregroundStyle(MetisStyle.muted) }
                    }
                    Stepper(value: $preferences.sessionMinutes, in: 15...120, step: 15) {
                        HStack { Text("Suggested session length"); Spacer(); Text("\(preferences.sessionMinutes) min").foregroundStyle(MetisStyle.muted) }
                    }
                    Text("Metis balances sessions across open days and prioritizes nearer deadlines. Work due next week gets a lighter first step.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                    Text("Study suggestions leave the Study timer's configured break between focus sessions.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }

                Section("Study reminders") {
                    Toggle("Remind me before a session", isOn: $preferences.studyRemindersEnabled)
                    if preferences.studyRemindersEnabled {
                        Picker("Reminder time", selection: $preferences.studyReminderMinutesBefore) {
                            if !StudyReminderLeadTime.options.contains(where: { $0.minutes == preferences.studyReminderMinutesBefore }) {
                                Text(StudyReminderLeadTime.title(for: preferences.studyReminderMinutesBefore))
                                    .tag(preferences.studyReminderMinutesBefore)
                            }
                            ForEach(StudyReminderLeadTime.options) { option in
                                Text(option.title).tag(option.minutes)
                            }
                        }
                        .pickerStyle(.menu)
                        Text("Metis schedules local notifications for planned study sessions. Notification permission is required.")
                            .font(.footnote).foregroundStyle(MetisStyle.muted)
                    }
                }

                if minute(from: latest) <= minute(from: earliest) {
                    Section {
                        Label("Choose a finish time later than your study start.", systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(MetisStyle.red)
                    }
                }
            }
            .navigationTitle("Plan preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        preferences.earliestStudyMinute = minute(from: earliest)
                        preferences.latestStudyMinute = minute(from: latest)
                        onSave(preferences)
                        dismiss()
                    }
                    .buttonStyle(.automatic)
                    .disabled(minute(from: latest) <= minute(from: earliest))
                }
            }
        }
    }

    private func minute(from date: Date) -> Int {
        Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
    }

    private static func date(forMinute minute: Int) -> Date {
        let value = min(max(0, minute), 24 * 60 - 1)
        return Calendar.current.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: .now) ?? .now
    }
}

private struct StudyReminderLeadTime: Identifiable {
    let minutes: Int
    let title: String
    var id: Int { minutes }

    static let options = [0, 15, 30, 60, 120, 360].map { StudyReminderLeadTime(minutes: $0, title: Self.title(for: $0)) }

    static func title(for minutes: Int) -> String {
        return switch minutes {
        case 0: "At session start"
        case 15: "15 minutes before"
        case 30: "30 minutes before"
        case 60: "1 hour before"
        case 120: "2 hours before"
        case 360: "6 hours before"
        default: "\(minutes) minutes before"
        }
    }
}

private extension Int {
    var formattedMinutes: String {
        guard self >= 60 else { return "\(self) min" }
        let hours = self / 60
        let minutes = self % 60
        return minutes == 0 ? "\(hours) hr" : "\(hours) hr \(minutes) min"
    }
}

