import SwiftUI
import UIKit
import UserNotifications

enum MetisStyle {
    static let ink = Color.primary
    static let muted = Color.secondary
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let navy = adaptive(light: "263F61", dark: "334D6E")
    static let blue = adaptive(light: "5278A8", dark: "B6D2F3")
    static let heroBlue = adaptive(light: "5278A8", dark: "3F5D82")
    static let border = Color(uiColor: .separator)
    static let green = adaptive(light: "4E846D", dark: "83B69F")
    static let red = adaptive(light: "A6545B", dark: "D4888D")

    private static func adaptive(light: String, dark: String) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let value = UInt64(hex, radix: 16) ?? 0
            return UIColor(
                red: Double((value >> 16) & 255) / 255,
                green: Double((value >> 8) & 255) / 255,
                blue: Double(value & 255) / 255,
                alpha: 1
            )
        })
    }
}

extension Color {
    init(hex: String) {
        let value = UInt64(hex, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 255) / 255,
            green: Double((value >> 8) & 255) / 255,
            blue: Double(value & 255) / 255
        )
    }
}

struct MetisRootView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Home", systemImage: "house") }
            PlanView()
                .tabItem { Label("Plan", systemImage: "calendar.badge.clock") }
            WorkView()
                .tabItem { Label("Work", systemImage: "checklist") }
            StudyView()
                .tabItem { Label("Study", systemImage: "timer") }
        }
        .tint(MetisStyle.blue)
    }
}

private enum HomeDeadlineItem: Identifiable {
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

    var deadline: Date {
        switch self {
        case .assignment(let assignment): assignment.dueDate
        case .exam(let exam): exam.date
        }
    }

    var durationMinutes: Int {
        switch self {
        case .assignment(let assignment): assignment.estimatedMinutes
        case .exam(let exam): exam.durationMinutes
        }
    }

    var priority: AssignmentPriority? {
        guard case .assignment(let assignment) = self else { return nil }
        return assignment.priority
    }

    var priorityRank: Int {
        switch priority {
        case .high: 0
        case .normal, nil: 1
        case .low: 2
        }
    }
}

struct TodayView: View {
    @EnvironmentObject private var store: MetisStore
    @State private var activeSheet: HomeSheet?

    private var upcomingDeadlines: [HomeDeadlineItem] {
        let assignments = store.assignments
            .filter { $0.status != .submitted && $0.status != .graded }
            .map(HomeDeadlineItem.assignment)
        let exams = store.exams
            .filter { $0.date >= .now }
            .map(HomeDeadlineItem.exam)

        return (assignments + exams).sorted { lhs, rhs in
            if lhs.deadline != rhs.deadline { return lhs.deadline < rhs.deadline }
            if lhs.priorityRank != rhs.priorityRank { return lhs.priorityRank < rhs.priorityRank }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private var averageGradeLabel: String {
        let grades = store.assignments.compactMap(\.grade)
        guard !grades.isEmpty else { return "—" }
        let average = grades.reduce(0.0) { $0 + $1.percentage } / Double(grades.count)
        return "\(store.gradeScale.letter(for: average)) · \(average.formatted(.number.precision(.fractionLength(0...1))))%"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("METIS").font(.system(size: 11, weight: .bold)).tracking(1.5).foregroundStyle(MetisStyle.blue)
                            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(MetisStyle.muted)
                        }
                        Spacer()
                        Button { activeSheet = .settings } label: {
                            ToolbarCircleIcon(symbol: "gearshape")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Settings")
                    }

                    HStack(spacing: 11) {
                        SummaryTile(title: "Open work", value: "\(store.assignments.filter { $0.status == .notStarted || $0.status == .inProgress }.count + store.exams.count)", symbol: "circle.dashed")
                        SummaryTile(title: "Modules", value: "\(store.courses.count)", symbol: "square.grid.2x2")
                        SummaryTile(title: "Average grade", value: averageGradeLabel, symbol: "chart.bar")
                    }

                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("Make room for\na little momentum.")
                                .font(.system(size: 25, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                            Text("Your work, your pace. Start with one clear next step.")
                                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.82))
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 4) {
                            Image(systemName: "clock.fill").font(.system(size: 12, weight: .semibold))
                            Text(String(format: "%.1f", Double(store.totalStudySeconds) / 3600) + "h")
                                .font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit()
                            Text("STUDIED").font(.system(size: 8, weight: .bold)).tracking(0.8)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 12)
                        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .padding(21).frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [MetisStyle.navy, MetisStyle.heroBlue], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 25, style: .continuous))

                    Button { activeSheet = .documentTools } label: {
                        HStack(spacing: 13) {
                            Image(systemName: "doc.on.doc.fill")
                                .font(.system(size: 17, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                                .frame(width: 42, height: 42).background(MetisStyle.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("PDF & image tools").font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                                Text("Convert PDFs and images offline").font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(MetisStyle.muted)
                        }
                        .padding(13).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 17).stroke(MetisStyle.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 11) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Up next").font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                            Text("Ordered by deadline, then priority").font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                        }
                        if !upcomingDeadlines.isEmpty {
                            ForEach(upcomingDeadlines.prefix(3)) { item in
                                NavigationLink {
                                    switch item {
                                    case .assignment(let assignment):
                                        AssignmentDetailView(assignmentID: assignment.id)
                                    case .exam(let exam):
                                        ExamEditorView(exam: exam)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack {
                                            Text(store.course(for: item.courseID)?.name ?? "Module")
                                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                                            Spacer()
                                            if let priority = item.priority {
                                                PriorityBadge(priority: priority)
                                            } else {
                                                Label("Exam", systemImage: "text.book.closed.fill")
                                                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(MetisStyle.red)
                                            }
                                        }
                                        Text(item.title).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                                        HStack {
                                            Label(item.deadline.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar")
                                                .lineLimit(1).minimumScaleFactor(0.85)
                                            Spacer(minLength: 6)
                                            Text(item.durationMinutes.formattedMinutes).lineLimit(1)
                                        }
                                        .font(.system(size: 12, weight: .medium)).foregroundStyle(MetisStyle.muted)
                                    }
                                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(MetisStyle.border, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.seal").font(.system(size: 23)).foregroundStyle(MetisStyle.green)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Nothing due yet").font(.system(size: 15, weight: .semibold)).foregroundStyle(MetisStyle.ink)
                                    Text("Add an assignment or exam whenever you’re ready.").font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                                }
                            }
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 20))
                        }
                    }

                }
                .padding(18)
            }
            .background(MetisStyle.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .settings:
                    SettingsView()
                case .documentTools:
                    NavigationStack { DocumentToolsView() }
                }
            }
        }
    }
}

private struct SettingsView: View {
    @AppStorage("metis.darkMode") private var darkMode = false
    @EnvironmentObject private var store: MetisStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingGradeScaleEditor = false
    @State private var notificationAuthorizationStatus: UNAuthorizationStatus = .notDetermined
    @State private var notificationAlertsEnabled = true
    @State private var isRequestingNotifications = false
    @State private var testNotificationMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Toggle(isOn: $darkMode) {
                        Label("Dark mode", systemImage: darkMode ? "moon.fill" : "sun.max.fill")
                    }
                    Text("Choose the look that feels comfortable for studying.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }
                Section("Notifications") {
                    Label(notificationStatusTitle, systemImage: notificationStatusSymbol)
                        .font(.subheadline.weight(.medium))
                    Text(notificationStatusMessage)
                        .font(.footnote).foregroundStyle(MetisStyle.muted)

                    switch notificationAuthorizationStatus {
                    case .denied:
                        Button {
                            openSystemNotificationSettings()
                        } label: {
                            Label("Open iOS Settings", systemImage: "gearshape")
                        }
                    case .notDetermined:
                        Button {
                            requestNotificationPermission()
                        } label: {
                            Label(isRequestingNotifications ? "Requesting…" : "Enable notifications", systemImage: "bell.badge")
                        }
                        .disabled(isRequestingNotifications)
                    case .authorized, .provisional, .ephemeral:
                        Button {
                            store.refreshLocalNotifications()
                            sendTestNotification()
                        } label: {
                            Label("Send test notification", systemImage: "bell.badge")
                        }
                        if !notificationAlertsEnabled {
                            Button {
                                openSystemNotificationSettings()
                            } label: {
                                Label("Turn on notification alerts", systemImage: "gearshape")
                            }
                        }
                    @unknown default:
                        Button {
                            openSystemNotificationSettings()
                        } label: {
                            Label("Check iOS Settings", systemImage: "gearshape")
                        }
                    }
                    if let testNotificationMessage {
                        Text(testNotificationMessage)
                            .font(.footnote).foregroundStyle(MetisStyle.muted)
                    }
                }
                Section("Grading") {
                    Button { showingGradeScaleEditor = true } label: {
                        HStack {
                            Label("Letter grade scale", systemImage: "slider.horizontal.3")
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(MetisStyle.muted)
                        }
                    }
                    Text("One scale is used for every module and for the average grade on Home.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }
                Section("About") {
                    LabeledContent("Version", value: appVersionLabel)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .buttonStyle(.automatic)
                }
            }
            .sheet(isPresented: $showingGradeScaleEditor) {
                GradeScaleEditorView(scale: store.gradeScale)
            }
        }
        .onAppear {
            MetisNotificationDelegate.install()
            refreshNotificationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshNotificationStatus()
                store.refreshLocalNotificationsIfAuthorized()
            }
        }
        .preferredColorScheme(darkMode ? .dark : .light)
    }

    private var appVersionLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let buildNumber = info?["CFBundleVersion"] as? String ?? "Unknown"
        return "Metis \(version) \(buildNumber)"
    }

    private var notificationStatusTitle: String {
        if hasNotificationAccess && !notificationAlertsEnabled {
            return "Notification alerts are off"
        }
        switch notificationAuthorizationStatus {
        case .authorized, .provisional, .ephemeral: return "Notifications are enabled"
        case .denied: return "Notifications are turned off"
        case .notDetermined: return "Notifications are not enabled yet"
        @unknown default: return "Notification status unavailable"
        }
    }

    private var notificationStatusSymbol: String {
        if hasNotificationAccess && !notificationAlertsEnabled {
            return "bell.slash.fill"
        }
        switch notificationAuthorizationStatus {
        case .authorized, .provisional, .ephemeral: return "bell.badge.fill"
        case .denied: return "bell.slash.fill"
        case .notDetermined: return "bell"
        @unknown default: return "bell"
        }
    }

    private var notificationStatusMessage: String {
        if hasNotificationAccess && !notificationAlertsEnabled {
            return "Metis has permission, but iOS has alerts turned off. Enable alerts and banners in iOS Settings."
        }
        switch notificationAuthorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return "Metis can send deadline and study-session reminders. Send a test to check delivery."
        case .denied:
            return "iOS blocked reminders for Metis. Turn on Allow Notifications in system Settings."
        case .notDetermined:
            return "Allow notifications so Metis can remind you about deadlines and planned study sessions."
        @unknown default:
            return "Check notification access in iOS Settings."
        }
    }

    private var hasNotificationAccess: Bool {
        notificationAuthorizationStatus == .authorized
            || notificationAuthorizationStatus == .provisional
            || notificationAuthorizationStatus == .ephemeral
    }

    private func refreshNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                notificationAuthorizationStatus = settings.authorizationStatus
                notificationAlertsEnabled = settings.alertSetting == .enabled
            }
        }
    }

    private func requestNotificationPermission() {
        isRequestingNotifications = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            DispatchQueue.main.async {
                isRequestingNotifications = false
                refreshNotificationStatus()
                store.refreshLocalNotificationsIfAuthorized()
            }
        }
    }

    private func openSystemNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Metis notification test"
        content.body = "Local notifications are reaching this device."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        let request = UNNotificationRequest(
            identifier: "metis.test.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request) { error in
            DispatchQueue.main.async {
                testNotificationMessage = error.map {
                    "Could not schedule the test: \($0.localizedDescription)"
                } ?? "Test notification queued. It should arrive in about 3 seconds."
            }
        }
    }
}

private enum HomeSheet: String, Identifiable {
    case settings
    case documentTools
    var id: String { rawValue }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(MetisStyle.blue)
            Text(value).font(.system(size: 21, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink).lineLimit(1).minimumScaleFactor(0.62)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(MetisStyle.muted).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(13)
        .frame(height: 104, alignment: .leading)
        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(MetisStyle.border, lineWidth: 1))
    }
}

private struct ToolbarCircleIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(MetisStyle.blue)
            .frame(width: 38, height: 38)
            .background(MetisStyle.card, in: Circle())
            .overlay(Circle().stroke(MetisStyle.border, lineWidth: 1))
    }
}

struct WorkView: View {
    @EnvironmentObject private var store: MetisStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Keep modules, assignments, and exams together. Choose a section to manage it.")
                        .font(.system(size: 13)).foregroundStyle(MetisStyle.muted)
                    NavigationLink {
                        AssignmentsView(embedded: true)
                    } label: {
                        workCard(
                            title: "Assignments",
                            count: "\(store.assignments.count)",
                            detail: "Deadlines, tasks, and grades",
                            symbol: "checklist"
                        )
                    }
                    .buttonStyle(.plain)
                    NavigationLink {
                        ExamsView(embedded: true)
                    } label: {
                        workCard(
                            title: "Exams",
                            count: "\(store.exams.count)",
                            detail: "Exam dates and preparation",
                            symbol: "text.book.closed"
                        )
                    }
                    .buttonStyle(.plain)
                    NavigationLink {
                        ModulesView(embedded: true)
                    } label: {
                        workCard(
                            title: "Modules",
                            count: "\(store.courses.count)",
                            detail: "Classes and subjects",
                            symbol: "square.grid.2x2"
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
            }
            .background(MetisStyle.canvas.ignoresSafeArea())
            .navigationTitle("Work")
        }
    }

    private func workCard(title: String, count: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                .frame(width: 44, height: 44).background(MetisStyle.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                Text(detail).font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
            }
            Spacer()
            Text(count).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.blue)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(MetisStyle.muted)
        }
        .padding(15).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(MetisStyle.border, lineWidth: 1))
    }
}

private enum WorkEditorSheet: String, Identifiable {
    case assignment
    case exam
    case module

    var id: String { rawValue }
}

private struct QuietEmptyState: View {
    let symbol: String
    let createTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 13) {
            ZStack {
                Circle().fill(MetisStyle.blue.opacity(0.12)).frame(width: 76, height: 76)
                Image(systemName: symbol)
                    .font(.system(size: 29, weight: .light))
                    .foregroundStyle(MetisStyle.blue)
                Image(systemName: "sparkle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MetisStyle.blue)
                    .offset(x: 29, y: -27)
            }
            Text("It's quiet here..")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(MetisStyle.ink)
            Text("You haven't created any tasks yet. Start by creating your first task to see it here!")
                .font(.system(size: 13))
                .foregroundStyle(MetisStyle.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 290)
            Button(action: action) {
                Label(createTitle, systemImage: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(MetisStyle.navy)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}

struct AssignmentsView: View {
    @EnvironmentObject private var store: MetisStore
    private let embedded: Bool
    @State private var filter: AssignmentStatus?
    @State private var activeSheet: WorkEditorSheet?

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    private var visibleAssignments: [Assignment] {
        store.assignments.filter { filter == nil || $0.status == filter }
    }

    var body: some View {
        Group {
            if embedded {
                screen
            } else {
                NavigationStack { screen }
            }
        }
    }

    private var screen: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text("Track deadlines, priorities, subtasks, and grades in one place.")
                        .font(.system(size: 13)).foregroundStyle(MetisStyle.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("All", selected: filter == nil) { filter = nil }
                            ForEach(AssignmentStatus.allCases) { status in
                                chip(status.rawValue, selected: filter == status) { filter = status }
                            }
                        }
                    }
                    if store.assignments.isEmpty {
                        QuietEmptyState(
                            symbol: "checklist",
                            createTitle: store.courses.isEmpty ? "Create module" : "Create assignment"
                        ) {
                            activeSheet = store.courses.isEmpty ? .module : .assignment
                        }
                        .frame(minHeight: max(geometry.size.height - 115, 330))
                    } else if visibleAssignments.isEmpty {
                        Text("No assignments match this status.")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(MetisStyle.muted)
                            .frame(maxWidth: .infinity, minHeight: max(geometry.size.height - 115, 330))
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(visibleAssignments) { assignment in
                                assignmentCard(assignment)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .background(MetisStyle.canvas.ignoresSafeArea())
        .navigationTitle("Assignments")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { activeSheet = store.courses.isEmpty ? .module : .assignment } label: { ToolbarCircleIcon(symbol: "plus") }
                    .accessibilityLabel(store.courses.isEmpty ? "Add module" : "Add assignment")
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .assignment: AssignmentEditorView()
            case .exam: ExamEditorView()
            case .module: ModuleEditorSheet()
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? .white : MetisStyle.muted)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(selected ? MetisStyle.navy : MetisStyle.card, in: Capsule())
                .overlay(Capsule().stroke(selected ? MetisStyle.navy : MetisStyle.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func assignmentCard(_ assignment: Assignment) -> some View {
        HStack(spacing: 0) {
            NavigationLink {
                AssignmentDetailView(assignmentID: assignment.id)
            } label: {
                AssignmentRow(
                    assignment: assignment,
                    courseName: store.course(for: assignment.courseID)?.name ?? "Module",
                    gradeSummary: assignment.grade?.summary(using: store.gradeScale)
                )
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Menu {
                Button(role: .destructive) { store.deleteAssignment(assignment) } label: {
                    Label("Delete assignment", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MetisStyle.muted)
                    .frame(width: 38, height: 38)
                    .contentShape(Rectangle())
            }
            .padding(.trailing, 7)
        }
        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(MetisStyle.border, lineWidth: 1))
    }
}

struct ExamsView: View {
    @EnvironmentObject private var store: MetisStore
    private let embedded: Bool
    @State private var activeSheet: WorkEditorSheet?

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    private var orderedExams: [Exam] {
        store.exams.sorted { $0.date < $1.date }
    }

    var body: some View {
        Group {
            if embedded {
                screen
            } else {
                NavigationStack { screen }
            }
        }
    }

    private var screen: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text("See what’s coming and give each exam room for preparation.")
                        .font(.system(size: 13)).foregroundStyle(MetisStyle.muted)
                    if orderedExams.isEmpty {
                        QuietEmptyState(
                            symbol: "text.book.closed",
                            createTitle: store.courses.isEmpty ? "Create module" : "Create exam"
                        ) {
                            activeSheet = store.courses.isEmpty ? .module : .exam
                        }
                        .frame(minHeight: max(geometry.size.height - 75, 360))
                    } else {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles").foregroundStyle(MetisStyle.blue)
                            Text("Metis targets five hours of preparation before each exam. Generate a weekly plan to place sessions around your routine.")
                                .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        LazyVStack(spacing: 10) {
                            ForEach(orderedExams) { exam in
                                examCard(exam)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .background(MetisStyle.canvas.ignoresSafeArea())
        .navigationTitle("Exams")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { activeSheet = store.courses.isEmpty ? .module : .exam } label: { ToolbarCircleIcon(symbol: "plus") }
                    .accessibilityLabel(store.courses.isEmpty ? "Add module" : "Add exam")
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .assignment: AssignmentEditorView()
            case .exam: ExamEditorView()
            case .module: ModuleEditorSheet()
            }
        }
    }

    private func examCard(_ exam: Exam) -> some View {
        HStack(spacing: 0) {
            NavigationLink {
                ExamEditorView(exam: exam)
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(exam.title).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Spacer(minLength: 8)
                        Text(exam.date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                    }
                    Text(store.course(for: exam.courseID)?.name ?? "Module")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(MetisStyle.muted)
                    HStack(spacing: 12) {
                        Label(exam.date.formatted(.dateTime.weekday(.wide).hour().minute()), systemImage: "calendar")
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Label(exam.durationMinutes.formattedMinutes, systemImage: "clock").lineLimit(1)
                    }
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Menu {
                Button(role: .destructive) { store.deleteExam(exam) } label: {
                    Label("Delete exam", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MetisStyle.muted)
                    .frame(width: 38, height: 38)
                    .contentShape(Rectangle())
            }
            .padding(.trailing, 7)
        }
        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(MetisStyle.border, lineWidth: 1))
    }
}

struct ExamEditorView: View {
    @EnvironmentObject private var store: MetisStore
    @Environment(\.dismiss) private var dismiss
    private let original: Exam?
    @State private var title: String
    @State private var courseID: UUID
    @State private var date: Date
    @State private var durationMinutes: Int

    init(exam: Exam? = nil) {
        original = exam
        _title = State(initialValue: exam?.title ?? "")
        _courseID = State(initialValue: exam?.courseID ?? UUID())
        let calendar = Calendar.current
        let suggestedDate = calendar.date(byAdding: .day, value: 7, to: .now) ?? .now
        let savedDate = exam?.date ?? calendar.date(bySettingHour: 9, minute: 0, second: 0, of: suggestedDate) ?? suggestedDate
        let savedTime = calendar.dateComponents([.hour, .minute], from: savedDate)
        let legacyDateOnly = exam != nil && savedTime.hour == 0 && savedTime.minute == 0
        _date = State(initialValue: legacyDateOnly
            ? calendar.date(bySettingHour: 9, minute: 0, second: 0, of: savedDate) ?? savedDate
            : savedDate)
        _durationMinutes = State(initialValue: exam?.durationMinutes ?? 120)
    }

    var body: some View {
        Form {
            Section("Exam") {
                TextField("Exam title", text: $title).textInputAutocapitalization(.sentences)
                Picker("Module", selection: $courseID) {
                    ForEach(store.courses) { module in Text(module.name).tag(module.id) }
                }
                DatePicker("Exam date and start time", selection: $date, displayedComponents: [.date, .hourAndMinute])
                Picker("Exam duration", selection: $durationMinutes) {
                    if durationMinutes < 30 || durationMinutes > 480 || durationMinutes % 15 != 0 {
                        Text(durationMinutes.formattedMinutes).tag(durationMinutes)
                    }
                    ForEach(Array(stride(from: 30, through: 480, by: 15)), id: \.self) { minutes in
                        Text(minutes.formattedMinutes).tag(minutes)
                    }
                }
                .pickerStyle(.menu)
            }
            Section {
                Label("Metis targets five hours of preparation before the exam, fitted around your classes and commitments.", systemImage: "sparkles")
                    .font(.footnote).foregroundStyle(MetisStyle.muted)
                Text("Study time appears after you generate a weekly plan. You can edit, move, or pass on each session.")
                    .font(.footnote).foregroundStyle(MetisStyle.muted)
            }
        }
        .navigationTitle(original == nil ? "New exam" : "Edit exam")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if store.course(for: courseID) == nil, let first = store.courses.first { courseID = first.id }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .buttonStyle(.automatic)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.courses.isEmpty)
            }
        }
    }

    private func save() {
        var exam = original ?? Exam(title: title, courseID: courseID, date: date)
        exam.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        exam.courseID = courseID
        let calendar = Calendar.current
        exam.date = calendar.date(
            bySettingHour: calendar.component(.hour, from: date),
            minute: calendar.component(.minute, from: date),
            second: 0,
            of: date
        ) ?? date
        exam.durationMinutes = durationMinutes
        store.saveExam(exam)
        dismiss()
    }
}

private struct AssignmentRow: View {
    let assignment: Assignment
    let courseName: String
    let gradeSummary: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(courseName.uppercased()).font(.system(size: 10, weight: .bold)).tracking(0.8).foregroundStyle(MetisStyle.blue)
                Spacer()
                PriorityBadge(priority: assignment.priority)
            }
            Text(assignment.title).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                Text(assignment.dueDate.formatted(date: .abbreviated, time: .shortened))
                Text("·")
                Text(assignment.status.rawValue)
                Spacer()
                Text(gradeSummary ?? assignment.estimatedMinutes.formattedMinutes)
            }
            .font(.system(size: 10, weight: .medium)).foregroundStyle(MetisStyle.muted)
        }
        .padding(.vertical, 7).contentShape(Rectangle())
    }
}

private struct PriorityBadge: View {
    let priority: AssignmentPriority
    private var color: Color {
        switch priority {
        case .low: MetisStyle.muted
        case .normal: MetisStyle.blue
        case .high: MetisStyle.red
        }
    }
    var body: some View {
        Text(priority.rawValue).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 4).background(color.opacity(0.1), in: Capsule())
    }
}

struct ModulesView: View {
    @EnvironmentObject private var store: MetisStore
    private let embedded: Bool
    @State private var showingModuleEditor = false
    @State private var editingModule: Course?
    @State private var pendingDelete: Course?

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    var body: some View {
        Group {
            if embedded {
                screen
            } else {
                NavigationStack { screen }
            }
        }
    }

    private var screen: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text("Organize your classes and subjects, then connect assignments and exams to them.")
                        .font(.system(size: 13)).foregroundStyle(MetisStyle.muted)
                    if store.courses.isEmpty {
                        QuietEmptyState(symbol: "books.vertical", createTitle: "Create module") {
                            editingModule = nil
                            showingModuleEditor = true
                        }
                        .frame(minHeight: max(geometry.size.height - 75, 360))
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(store.courses) { course in
                                moduleCard(course)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .background(MetisStyle.canvas.ignoresSafeArea())
        .navigationTitle("Modules")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editingModule = nil; showingModuleEditor = true } label: { ToolbarCircleIcon(symbol: "plus") }
                    .accessibilityLabel("Add module")
            }
        }
        .sheet(isPresented: $showingModuleEditor) {
            ModuleEditorSheet(module: editingModule)
        }
        .confirmationDialog("Delete this module and its assignments and exams?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button("Delete module, assignments, and exams", role: .destructive) {
                if let pendingDelete { store.deleteCourse(pendingDelete) }
                pendingDelete = nil
            }
        }
    }

    private func moduleCard(_ course: Course) -> some View {
        HStack(spacing: 0) {
            Button {
                editingModule = course
                showingModuleEditor = true
            } label: {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(hex: course.colorHex))
                        .frame(width: 8, height: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.name).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        let assignments = store.assignments.filter { $0.courseID == course.id }.count
                        let exams = store.exams.filter { $0.courseID == course.id }.count
                        Text("\(assignments) assignments · \(exams) exams")
                            .font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "pencil").font(.system(size: 13, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Menu {
                Button {
                    editingModule = course
                    showingModuleEditor = true
                } label: {
                    Label("Edit module", systemImage: "pencil")
                }
                Button(role: .destructive) { pendingDelete = course } label: {
                    Label("Delete module", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MetisStyle.muted)
                    .frame(width: 38, height: 38)
                    .contentShape(Rectangle())
            }
            .padding(.trailing, 7)
        }
        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(MetisStyle.border, lineWidth: 1))
    }
}

private struct GradeScaleEditorView: View {
    @EnvironmentObject private var store: MetisStore
    @Environment(\.dismiss) private var dismiss
    @State private var bands: [GradeBand]
    @State private var showValidationError = false

    init(scale: GradeScale) {
        _bands = State(initialValue: scale.bands)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Letter grade cutoffs") {
                    ForEach($bands) { $band in
                        HStack(spacing: 12) {
                            TextField("Grade", text: $band.letter)
                                .textInputAutocapitalization(.characters)
                                .frame(width: 54)
                            Spacer()
                            Text("at least").font(.footnote).foregroundStyle(MetisStyle.muted)
                            TextField("0", value: $band.minimumPercentage, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 44)
                            Text("%").foregroundStyle(MetisStyle.muted)
                            Button(role: .destructive) {
                                guard bands.count > 1,
                                      let index = bands.firstIndex(where: { $0.id == band.id }) else { return }
                                bands.remove(at: index)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .disabled(bands.count <= 1)
                            .accessibilityLabel("Delete \(band.letter) grade")
                        }
                    }
                }
                Section {
                    Text("When a letter is entered, Metis converts it to the midpoint of that grade band. Percentage and fraction entries keep their exact percentage, then display the matching letter.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }
            }
            .navigationTitle("Grade scale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .buttonStyle(.automatic)
                }
            }
            .alert("Check the grade scale", isPresented: $showValidationError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Each grade needs a unique letter, and each cutoff must be between 0 and 100.")
            }
        }
    }

    private func save() {
        let labels = bands.map { $0.letter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        let cutoffs = bands.map(\.minimumPercentage)
        guard labels.allSatisfy({ !$0.isEmpty }), Set(labels).count == labels.count,
              cutoffs.allSatisfy({ (0...100).contains($0) }), Set(cutoffs).count == cutoffs.count else {
            showValidationError = true
            return
        }
        store.updateGradeScale(GradeScale(bands: zip(bands, labels).map { pair in
            var updated = pair.0
            updated.letter = pair.1
            return updated
        }))
        dismiss()
    }
}

private struct ModuleEditorSheet: View {
    @EnvironmentObject private var store: MetisStore
    @Environment(\.dismiss) private var dismiss
    private let module: Course?
    @State private var name: String
    @FocusState private var nameIsFocused: Bool

    init(module: Course? = nil) {
        self.module = module
        _name = State(initialValue: module?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Module details") {
                    TextField("Module name", text: $name)
                        .textInputAutocapitalization(.words)
                        .focused($nameIsFocused)
                }
                Section { Text("Your module list is saved on this device.").font(.footnote).foregroundStyle(MetisStyle.muted) }
            }
            .navigationTitle(module == nil ? "New module" : "Edit module").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let module {
                            store.updateCourseName(module, name: name)
                        } else {
                            store.addCourse(name)
                        }
                        dismiss()
                    }
                    .buttonStyle(.automatic)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { if module == nil { nameIsFocused = true } }
        }
        .presentationDetents([.medium])
    }
}

struct AssignmentEditorView: View {
    @EnvironmentObject private var store: MetisStore
    @Environment(\.dismiss) private var dismiss
    private let original: Assignment?
    @State private var title: String
    @State private var courseID: UUID
    @State private var dueDate: Date
    @State private var priority: AssignmentPriority
    @State private var estimatedMinutes: Int
    @State private var status: AssignmentStatus
    @State private var gradeValue: String
    @State private var gradeFormat: GradeEntryFormat
    @State private var reminderOffsets: Set<Int>
    @State private var usesCustomReminder: Bool
    @State private var customReminderDate: Date
    @State private var showGradeError = false
    @FocusState private var focusedField: EntryField?

    private enum EntryField: Hashable {
        case title
        case grade
    }

    init(assignment: Assignment? = nil) {
        let dueDate = assignment?.dueDate ?? Calendar.current.date(byAdding: .day, value: 3, to: .now) ?? .now
        original = assignment
        _title = State(initialValue: assignment?.title ?? "")
        _courseID = State(initialValue: assignment?.courseID ?? UUID())
        _dueDate = State(initialValue: dueDate)
        _priority = State(initialValue: assignment?.priority ?? .normal)
        _estimatedMinutes = State(initialValue: assignment?.estimatedMinutes ?? 60)
        _status = State(initialValue: assignment?.status ?? .notStarted)
        _gradeValue = State(initialValue: assignment?.grade?.enteredValue ?? "")
        _gradeFormat = State(initialValue: assignment?.grade?.format ?? .percentage)
        _reminderOffsets = State(initialValue: Set(assignment?.effectiveReminderOffsetsMinutes ?? [360, 60]))
        _usesCustomReminder = State(initialValue: assignment?.customReminderDate != nil)
        _customReminderDate = State(initialValue: assignment?.customReminderDate ?? dueDate.addingTimeInterval(-3600))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Assignment") {
                    TextField("Assignment title", text: $title)
                        .textInputAutocapitalization(.sentences)
                        .focused($focusedField, equals: .title)
                    Picker("Module", selection: $courseID) {
                        ForEach(store.courses) { course in Text(course.name).tag(course.id) }
                    }
                    DatePicker("Due date", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                    Picker("Priority", selection: $priority) {
                        ForEach(AssignmentPriority.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Status", selection: $status) {
                        ForEach(AssignmentStatus.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Estimated time", selection: $estimatedMinutes) {
                        if estimatedMinutes < 15 || estimatedMinutes > 1200 || estimatedMinutes % 15 != 0 {
                            Text(estimatedMinutes.formattedMinutes).tag(estimatedMinutes)
                        }
                        ForEach(Array(stride(from: 15, through: 1200, by: 15)), id: \.self) { minutes in
                            Text(minutes.formattedMinutes).tag(minutes)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Section("Deadline reminders") {
                    Text("Choose when Metis should remind you. iOS notification permission is required.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                    ForEach(ReminderLeadTime.options) { option in
                        Toggle(option.title, isOn: reminderBinding(for: option.minutes))
                    }
                    Toggle("Custom date and time", isOn: $usesCustomReminder)
                    if usesCustomReminder {
                        DatePicker("Remind me at", selection: $customReminderDate, displayedComponents: [.date, .hourAndMinute])
                        if customReminderDate <= .now {
                            Text("Choose a reminder time in the future.")
                                .font(.footnote).foregroundStyle(MetisStyle.red)
                        } else if customReminderDate >= dueDate {
                            Text("Choose a reminder time before the due date.")
                                .font(.footnote).foregroundStyle(MetisStyle.red)
                        }
                    }
                }
                Section("Grade") {
                    Picker("Enter as", selection: $gradeFormat) {
                        ForEach(GradeEntryFormat.allCases) { Text($0.rawValue).tag($0) }
                    }
                    TextField(gradeFormat.placeholder, text: $gradeValue)
                        .keyboardType(gradeFormat == .letter ? .default : .numbersAndPunctuation)
                        .textInputAutocapitalization(gradeFormat == .letter ? .characters : .never)
                        .focused($focusedField, equals: .grade)
                    if !gradeValue.isEmpty {
                        if let grade = GradeRecord.parse(gradeValue, format: gradeFormat, scale: store.gradeScale) {
                            Label("\(grade.summary(using: store.gradeScale)) when converted", systemImage: "checkmark.circle.fill")
                                .font(.footnote).foregroundStyle(MetisStyle.green)
                        } else {
                            Text(gradeFormat.placeholder).font(.footnote).foregroundStyle(MetisStyle.red)
                        }
                    }
                    if original?.grade != nil || !gradeValue.isEmpty {
                        Button("Remove grade", role: .destructive) { gradeValue = "" }
                    }
                    Text("Grades convert to a percentage and letter using the scale in general Settings.")
                        .font(.footnote).foregroundStyle(MetisStyle.muted)
                }
            }
            .navigationTitle(original == nil ? "New assignment" : "Edit assignment")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if store.course(for: courseID) == nil, let firstCourse = store.courses.first {
                    courseID = firstCourse.id
                }
                if original == nil {
                    focusedField = .title
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .buttonStyle(.automatic)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.courses.isEmpty || (usesCustomReminder && (customReminderDate <= .now || customReminderDate >= dueDate)))
                }
            }
            .alert("Check the grade", isPresented: $showGradeError) { Button("OK", role: .cancel) { } }
                message: { Text("Use a percentage from 0–100, a fraction like 17/20, or a letter such as B+.") }
        }
    }

    private func save() {
        let grade: GradeRecord?
        if gradeValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            grade = nil
        } else if let parsed = GradeRecord.parse(gradeValue, format: gradeFormat, scale: store.gradeScale) {
            grade = parsed
        } else {
            showGradeError = true
            return
        }
        var assignment = original ?? Assignment(title: title, courseID: courseID, dueDate: dueDate)
        assignment.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        assignment.courseID = courseID
        assignment.dueDate = dueDate
        assignment.priority = priority
        assignment.estimatedMinutes = estimatedMinutes
        assignment.status = status
        assignment.grade = grade
        assignment.reminderOffsetsMinutes = reminderOffsets.sorted(by: >)
        assignment.customReminderDate = usesCustomReminder ? customReminderDate : nil
        store.saveAssignment(assignment)
        dismiss()
    }

    private func reminderBinding(for minutes: Int) -> Binding<Bool> {
        Binding(
            get: { reminderOffsets.contains(minutes) },
            set: { enabled in
                var updated = reminderOffsets
                if enabled { updated.insert(minutes) } else { updated.remove(minutes) }
                reminderOffsets = updated
            }
        )
    }

}

private struct ReminderLeadTime: Identifiable {
    let minutes: Int
    let title: String
    var id: Int { minutes }

    static let options = [
        ReminderLeadTime(minutes: 0, title: "At the due time"),
        ReminderLeadTime(minutes: 15, title: "15 minutes before"),
        ReminderLeadTime(minutes: 30, title: "30 minutes before"),
        ReminderLeadTime(minutes: 60, title: "1 hour before"),
        ReminderLeadTime(minutes: 360, title: "6 hours before"),
        ReminderLeadTime(minutes: 1440, title: "1 day before"),
        ReminderLeadTime(minutes: 2880, title: "2 days before"),
        ReminderLeadTime(minutes: 10080, title: "1 week before")
    ]
}

struct AssignmentDetailView: View {
    @EnvironmentObject private var store: MetisStore
    @Environment(\.dismiss) private var dismiss
    let assignmentID: UUID
    @State private var showEditor = false
    @State private var showTaskEditor = false
    @State private var selectedTask: ChecklistItem?
    @State private var showDeleteConfirmation = false

    private var assignment: Assignment? { store.assignments.first { $0.id == assignmentID } }

    var body: some View {
        Group {
            if let assignment {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 11) {
                            HStack {
                                Text(store.course(for: assignment.courseID)?.name ?? "Module")
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(MetisStyle.blue)
                                Spacer(); PriorityBadge(priority: assignment.priority)
                            }
                            Text(assignment.title).font(.system(size: 25, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                            Label(assignment.dueDate.formatted(date: .complete, time: .shortened), systemImage: "calendar")
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(MetisStyle.muted)
                        }
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                        VStack(spacing: 0) {
                            detailLine("Status", assignment.status.rawValue, "circle.lefthalf.filled")
                            Divider().padding(.leading, 42)
                            detailLine("Estimated time", assignment.estimatedMinutes.formattedMinutes, "clock")
                            Divider().padding(.leading, 42)
                            detailLine("Grade", assignment.grade?.summary(using: store.gradeScale) ?? "Not graded yet", "chart.bar")
                        }
                        .padding(.horizontal, 15).background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 20))

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Task sheet").font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                                    Text("Small steps make work easier to start.").font(.system(size: 11)).foregroundStyle(MetisStyle.muted)
                                }
                                Spacer()
                                Button { showTaskEditor = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add subtask")
                            }
                            if assignment.checklist.isEmpty {
                                Text("Add subtasks and attach notes to each one.")
                                    .font(.system(size: 13)).foregroundStyle(MetisStyle.muted)
                                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 17))
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(assignment.checklist) { item in
                                        HStack(spacing: 11) {
                                            Button {
                                                store.updateChecklist(assignmentID: assignmentID) { items in
                                                    guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
                                                    items[index].isComplete.toggle()
                                                }
                                            } label: {
                                                Image(systemName: item.isComplete ? "checkmark.circle.fill" : "circle")
                                                    .font(.system(size: 21)).foregroundStyle(item.isComplete ? MetisStyle.green : MetisStyle.muted)
                                            }
                                            .buttonStyle(.plain)
                                            Button { selectedTask = item } label: {
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text(item.title).font(.system(size: 13, weight: .medium))
                                                        .foregroundStyle(item.isComplete ? MetisStyle.muted : MetisStyle.ink)
                                                        .strikethrough(item.isComplete)
                                                    Text(item.notes.isEmpty ? "Add a note" : item.notes)
                                                        .font(.system(size: 10)).foregroundStyle(MetisStyle.muted).lineLimit(1)
                                                }
                                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.horizontal, 13).padding(.vertical, 11).background(MetisStyle.card)
                                        if item.id != assignment.checklist.last?.id { Divider().padding(.leading, 46) }
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 17))
                            }
                        }
                    }
                    .padding(17)
                }
                .background(MetisStyle.canvas.ignoresSafeArea())
                .navigationTitle("Assignment").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Edit assignment", systemImage: "pencil") { showEditor = true }
                            Button(role: .destructive) { showDeleteConfirmation = true } label: {
                                Label("Delete assignment", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
                .sheet(isPresented: $showEditor) { AssignmentEditorView(assignment: assignment) }
                .confirmationDialog("Delete this assignment?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                    Button("Delete assignment", role: .destructive) {
                        store.deleteAssignment(assignment)
                        dismiss()
                    }
                }
                .sheet(isPresented: $showTaskEditor) {
                    ChecklistEditorView { item in
                        store.updateChecklist(assignmentID: assignmentID) { $0.append(item) }
                    }
                }
                .sheet(item: $selectedTask) { item in
                    ChecklistEditorView(item: item) { changed in
                        store.updateChecklist(assignmentID: assignmentID) { items in
                            guard let index = items.firstIndex(where: { $0.id == changed.id }) else { return }
                            items[index] = changed
                        }
                    }
                }
            } else {
                ContentUnavailableView("Assignment not found", systemImage: "doc.questionmark")
            }
        }
    }

    private func detailLine(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(MetisStyle.blue).frame(width: 23)
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(MetisStyle.muted)
            Spacer()
            Text(value).font(.system(size: 12, weight: .semibold)).foregroundStyle(MetisStyle.ink)
        }
        .padding(.vertical, 13)
    }
}

private struct ChecklistEditorView: View {
    @Environment(\.dismiss) private var dismiss
    private let original: ChecklistItem?
    private let onSave: (ChecklistItem) -> Void
    @State private var title: String
    @State private var notes: String
    @FocusState private var titleIsFocused: Bool

    init(item: ChecklistItem? = nil, onSave: @escaping (ChecklistItem) -> Void) {
        original = item
        self.onSave = onSave
        _title = State(initialValue: item?.title ?? "")
        _notes = State(initialValue: item?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Subtask") {
                    TextField("What’s the next small step?", text: $title)
                        .focused($titleIsFocused)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(3...7)
                }
            }
            .navigationTitle(original == nil ? "New subtask" : "Edit subtask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.buttonStyle(.automatic) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var item = original ?? ChecklistItem(title: title)
                        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(item)
                        dismiss()
                    }
                    .buttonStyle(.automatic)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { titleIsFocused = true }
        }
        .presentationDetents([.medium, .large])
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

