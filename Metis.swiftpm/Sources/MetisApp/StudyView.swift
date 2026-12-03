import SwiftUI

struct StudyView: View {
    @EnvironmentObject private var store: MetisStore
    @AppStorage("metis.focusMinutes") private var focusMinutes = 30
    @AppStorage("metis.breakMinutes") private var breakMinutes = 10
    @AppStorage("metis.appBlockingPreview.enabled") private var appBlockingPreviewEnabled = false

    @State private var selectedTarget: StudyTarget = .general
    @State private var showsAppBlockingPreviewSheet = false
    @State private var phase: TimerPhase = .focus
    @State private var timerState: TimerState = .ready
    @State private var secondsRemaining = 30 * 60
    @State private var phaseDurationSeconds = 30 * 60
    @State private var endDate: Date?
    @State private var activeSegmentStartedAt: Date?
    @State private var activeSegmentBudget: TimeInterval = 0
    @State private var completedActiveSeconds: TimeInterval = 0

    private let focusDurationsMinutes = [5, 10, 15, 20, 25, 30, 45, 60, 90, 120, 180, 240, 360, 480]

    private var displayedSeconds: Int {
        guard timerState == .running, let endDate else { return secondsRemaining }
        return max(0, Int(ceil(endDate.timeIntervalSinceNow)))
    }

    private var selectedAssignmentID: UUID? {
        switch selectedTarget {
        case .general: return nil
        case .assignment(let id): return id
        }
    }

    private var selectedTargetHint: String {
        switch selectedTarget {
        case .general:
            return "Log this as general study, or link the session to an assignment."
        case .assignment:
            return "Active focus time will be linked to this assignment."
        }
    }

    private var progress: Double {
        guard phaseDurationSeconds > 0 else { return 0 }
        return min(1, max(0, 1 - Double(displayedSeconds) / Double(phaseDurationSeconds)))
    }

    private var timerText: String {
        let hours = displayedSeconds / 3600
        let minutes = (displayedSeconds % 3600) / 60
        let seconds = displayedSeconds % 60
        return hours > 0
            ? String(format: "%02d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", displayedSeconds / 60, seconds)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("A little focus goes a long way.")
                            .font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Text("Only focus time is logged. Breaks and pauses never add to your study total.")
                            .font(.system(size: 13)).foregroundStyle(MetisStyle.muted)
                    }

                    timerCard

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Study target").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Picker("Focus on", selection: $selectedTarget) {
                            Text("General study").tag(StudyTarget.general)
                            Section("Assignments") {
                                ForEach(store.assignments) { assignment in
                                    Text("Assignment · \(assignment.title)").tag(StudyTarget.assignment(assignment.id))
                                }
                            }
                        }
                        .pickerStyle(.menu)
                        .disabled(timerState != .ready)
                        Text(selectedTargetHint).font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Timer settings").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Picker("Focus length", selection: $focusMinutes) {
                            Section("Short sessions") {
                                ForEach(focusDurationsMinutes.filter { $0 <= 60 }, id: \.self) { minutes in
                                    Text(focusDurationLabel(minutes)).tag(minutes)
                                }
                            }
                            Section("Long sessions") {
                                ForEach(focusDurationsMinutes.filter { $0 > 60 }, id: \.self) { minutes in
                                    Text(focusDurationLabel(minutes)).tag(minutes)
                                }
                            }
                        }
                        .pickerStyle(.menu)
                        Picker("Break length", selection: $breakMinutes) {
                            ForEach(1...30, id: \.self) { minutes in
                                Text("\(minutes) min").tag(minutes)
                            }
                        }
                        .pickerStyle(.menu)

                        Divider().overlay(MetisStyle.border)

                        Toggle(isOn: $appBlockingPreviewEnabled) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Block other apps during focus")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(MetisStyle.ink)
                                Text("Apps you exclude will stay available.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(MetisStyle.muted)
                            }
                        }
                        .tint(MetisStyle.blue)
                        .disabled(timerState != .ready)

                        if appBlockingPreviewEnabled {
                            Button {
                                showsAppBlockingPreviewSheet = true
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "app.badge")
                                        .foregroundStyle(MetisStyle.blue)
                                    Text("Choose apps to exclude")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(MetisStyle.ink)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(MetisStyle.muted)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(timerState != .ready)

                        }

                        Label("UI preview only — apps are not blocked yet.", systemImage: "eye")
                            .font(.system(size: 12))
                            .foregroundStyle(MetisStyle.muted)

                        Text("A break starts automatically after each completed focus interval.")
                            .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .padding(18)
            }
            .background(MetisStyle.canvas.ignoresSafeArea())
            .navigationTitle("Study")
            .task {
                while !Task.isCancelled {
                    refreshTimer()
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
            .onAppear {
                if timerState == .ready { resetToReady() }
            }
            .onChange(of: focusMinutes) { _, newValue in
                if timerState == .ready {
                    secondsRemaining = newValue * 60
                    phaseDurationSeconds = newValue * 60
                }
            }
            .sheet(isPresented: $showsAppBlockingPreviewSheet) {
                AppBlockingPreviewSheet()
            }
        }
    }

    private func focusDurationLabel(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) min" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours) hr" : "\(hours) hr \(remainder) min"
    }

    private var timerCard: some View {
        VStack(spacing: 17) {
            Text(phase == .focus ? "FOCUS" : "BREAK")
                .font(.system(size: 11, weight: .bold)).tracking(1.8)
                .foregroundStyle(MetisStyle.blue)

            ZStack {
                Circle().stroke(MetisStyle.border.opacity(0.35), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(MetisStyle.blue, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 5) {
                    Text(timerText)
                        .font(.system(size: 43, weight: .medium, design: .rounded))
                        .monospacedDigit().foregroundStyle(MetisStyle.ink)
                    Text(stateCaption).font(.system(size: 12, weight: .medium)).foregroundStyle(MetisStyle.muted)
                }
            }
            .frame(width: 220, height: 220)
            .padding(.vertical, 2)

            HStack(alignment: .center, spacing: 10) {
                Button(action: toggleTimer) {
                    Label(primaryButtonTitle, systemImage: primaryButtonSymbol)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .tint(MetisStyle.navy)

                if timerState != .ready {
                    Button(action: stopTimer) {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .tint(MetisStyle.red)
                    .frame(width: 86)
                }
            }
            if phase == .breakTime && timerState != .ready {
                Button("Skip break") { resetToReady() }
                    .font(.system(size: 13, weight: .semibold))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23).stroke(MetisStyle.border, lineWidth: 1))
    }

    private var stateCaption: String {
        switch timerState {
        case .ready: phase == .focus ? "Ready when you are" : "Break complete"
        case .running: phase == .focus ? "Stay with this step" : "Take a breather"
        case .paused: "Paused"
        }
    }

    private var primaryButtonTitle: String {
        switch timerState {
        case .ready: "Start focus"
        case .running: "Pause"
        case .paused: "Resume"
        }
    }

    private var primaryButtonSymbol: String {
        switch timerState {
        case .ready: "play.fill"
        case .running: "pause.fill"
        case .paused: "play.fill"
        }
    }

    private func toggleTimer() {
        switch timerState {
        case .ready:
            if phase == .focus {
                phaseDurationSeconds = focusMinutes * 60
                secondsRemaining = phaseDurationSeconds
                completedActiveSeconds = 0
            }
            beginRunningPhase()
        case .running:
            pauseTimer()
        case .paused:
            beginRunningPhase()
        }
    }

    private func beginRunningPhase() {
        timerState = .running
        endDate = Date().addingTimeInterval(TimeInterval(secondsRemaining))
        if phase == .focus {
            activeSegmentStartedAt = .now
            activeSegmentBudget = TimeInterval(secondsRemaining)
        }
    }

    private func pauseTimer() {
        guard let endDate else { return }
        let now = Date()
        let remaining = endDate.timeIntervalSince(now)
        guard remaining > 0 else {
            completePhase()
            return
        }
        secondsRemaining = Int(ceil(remaining))
        if phase == .focus { captureActiveSegment(at: now) }
        self.endDate = nil
        timerState = .paused
    }

    private func captureActiveSegment(at date: Date) {
        guard let activeSegmentStartedAt else { return }
        let elapsed = max(0, date.timeIntervalSince(activeSegmentStartedAt))
        completedActiveSeconds += min(elapsed, activeSegmentBudget)
        self.activeSegmentStartedAt = nil
        activeSegmentBudget = 0
    }

    private func refreshTimer() {
        guard timerState == .running, let endDate else { return }
        let remaining = endDate.timeIntervalSinceNow
        if remaining <= 0 {
            completePhase()
        } else {
            secondsRemaining = Int(ceil(remaining))
        }
    }

    private func completePhase() {
        if phase == .focus {
            store.recordStudySession(seconds: phaseDurationSeconds, assignmentID: selectedAssignmentID)
            completedActiveSeconds = 0
            activeSegmentStartedAt = nil
            phase = .breakTime
            phaseDurationSeconds = breakMinutes * 60
            secondsRemaining = phaseDurationSeconds
            beginRunningPhase()
        } else {
            resetToReady()
        }
    }

    private func stopTimer() {
        refreshTimer()
        if phase == .focus {
            if timerState == .running { captureActiveSegment(at: .now) }
            store.recordStudySession(seconds: min(Int(completedActiveSeconds.rounded()), phaseDurationSeconds), assignmentID: selectedAssignmentID)
        }
        resetToReady()
    }

    private func resetToReady() {
        phase = .focus
        timerState = .ready
        phaseDurationSeconds = focusMinutes * 60
        secondsRemaining = phaseDurationSeconds
        endDate = nil
        activeSegmentStartedAt = nil
        activeSegmentBudget = 0
        completedActiveSeconds = 0
    }
}

private struct AppBlockingPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "app.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(MetisStyle.blue)
                    .frame(width: 66, height: 66)
                    .background(MetisStyle.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))

                Text("App selection will appear here")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(MetisStyle.ink)
                    .multilineTextAlignment(.center)

                Text("This preview does not have access to iOS Screen Time app selection yet. When that access is available, you’ll be able to choose which apps stay available during focus.")
                    .font(.system(size: 14))
                    .foregroundStyle(MetisStyle.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Label("Metis will remain available during focus.", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(MetisStyle.blue)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MetisStyle.canvas.ignoresSafeArea())
            .navigationTitle("App exclusions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private enum StudyTarget: Hashable {
    case general
    case assignment(UUID)
}

private enum TimerPhase: Equatable {
    case focus
    case breakTime
}

private enum TimerState: Equatable {
    case ready
    case running
    case paused
}

