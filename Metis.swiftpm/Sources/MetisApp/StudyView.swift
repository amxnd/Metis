import SwiftUI

struct StudyView: View {
    @EnvironmentObject private var store: MetisStore
    @AppStorage("metis.focusMinutes") private var focusMinutes = 30
    @AppStorage("metis.breakMinutes") private var breakMinutes = 10

    @State private var selectedAssignmentID: UUID?
    @State private var selectedPlanBlockID: UUID?
    @State private var phase: TimerPhase = .focus
    @State private var timerState: TimerState = .ready
    @State private var secondsRemaining = 30 * 60
    @State private var phaseDurationSeconds = 30 * 60
    @State private var endDate: Date?
    @State private var activeSegmentStartedAt: Date?
    @State private var activeSegmentBudget: TimeInterval = 0
    @State private var completedActiveSeconds: TimeInterval = 0

    private var displayedSeconds: Int {
        guard timerState == .running, let endDate else { return secondsRemaining }
        return max(0, Int(ceil(endDate.timeIntervalSinceNow)))
    }

    private var upcomingStudyBlocks: [PlanBlock] {
        store.planBlocks
            .filter { $0.kind == .study && $0.status != .declined && ($0.status != .completed || $0.id == selectedPlanBlockID) }
            .filter { $0.startAt > .now || $0.id == selectedPlanBlockID }
            .sorted { $0.startAt < $1.startAt }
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
                        Text("Study session").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Picker("Assignment", selection: $selectedAssignmentID) {
                            Text("General study").tag(UUID?.none)
                            ForEach(store.assignments) { assignment in
                                Text(assignment.title).tag(Optional(assignment.id))
                            }
                        }
                        .pickerStyle(.menu)
                        .disabled(timerState != .ready || selectedPlanBlockID != nil)
                        Text("Choose an assignment to connect this session, or keep it as general study.")
                            .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Study routine").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Picker("Planned session", selection: $selectedPlanBlockID) {
                            Text("No planned session").tag(UUID?.none)
                            ForEach(upcomingStudyBlocks) { block in
                                Text("\(block.title) · \(block.startAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                                    .tag(Optional(block.id))
                            }
                        }
                        .pickerStyle(.menu)
                        .disabled(timerState != .ready)
                        if let selectedPlanBlockID,
                           let block = store.planBlocks.first(where: { $0.id == selectedPlanBlockID }) {
                            let creditedMinutes = store.creditedStudySeconds(for: block.id) / 60
                            Text("\(creditedMinutes) of \(block.durationMinutes) min credited. Start early if you like; active focus time counts toward this routine.")
                                .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                        } else {
                            Text("Choose an upcoming routine to start it early and credit your focus time to it.")
                                .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                        }
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MetisStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .onChange(of: selectedPlanBlockID) { _, id in
                        if let id, let block = store.planBlocks.first(where: { $0.id == id }) {
                            selectedAssignmentID = block.assignmentID
                        } else if id == nil {
                            selectedAssignmentID = nil
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Timer settings").font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(MetisStyle.ink)
                        Picker("Focus length", selection: $focusMinutes) {
                            ForEach(Array(stride(from: 5, through: 120, by: 5)), id: \.self) { minutes in
                                Text("\(minutes) min").tag(minutes)
                            }
                        }
                        .pickerStyle(.menu)
                        Picker("Break length", selection: $breakMinutes) {
                            ForEach(1...30, id: \.self) { minutes in
                                Text("\(minutes) min").tag(minutes)
                            }
                        }
                        .pickerStyle(.menu)
                        Text("A break starts automatically after each completed focus interval.")
                            .font(.system(size: 12)).foregroundStyle(MetisStyle.muted)
                    }
                    .padding(15)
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
        }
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
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(MetisStyle.navy)

                if timerState != .ready {
                    Button(action: stopTimer) {
                        Label("Stop", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(MetisStyle.red)
                    .frame(width: 104)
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
            store.recordStudySession(seconds: phaseDurationSeconds, assignmentID: selectedAssignmentID, planBlockID: selectedPlanBlockID)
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
            store.recordStudySession(seconds: min(Int(completedActiveSeconds.rounded()), phaseDurationSeconds), assignmentID: selectedAssignmentID, planBlockID: selectedPlanBlockID)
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

private enum TimerPhase: Equatable {
    case focus
    case breakTime
}

private enum TimerState: Equatable {
    case ready
    case running
    case paused
}
