import SwiftData
import SwiftUI

/// Focus Studio layout: Precision circular timer dial on the left,
/// daily goal progress + quick task queue + session log on the right.
struct ProductivityDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \QuickTask.createdAt, order: .reverse) private var tasks: [QuickTask]
    @Query(sort: \FocusSessionRecord.completedAt, order: .reverse) private var sessions: [FocusSessionRecord]

    @Bindable var preferences: UserPreferences
    let productivityEngine: ProductivityEngine

    @State private var newTaskTitle = ""

    private let theme = DS.ModuleIdentity.forModule(.productivity)

    private var completedToday: Int {
        ProductivityStatsCalculator.completedFocusSessionsToday(from: sessions)
    }

    private var focusMinutesToday: Int {
        ProductivityStatsCalculator.focusMinutesToday(from: sessions)
    }

    private var streakDays: Int {
        ProductivityStatsCalculator.currentStreakDays(from: sessions)
    }

    private var activeDialAccent: Color {
        switch productivityEngine.activeItem {
        case .pomodoro:
            return productivityEngine.pomodoro.phase == .focus ? theme.accent : theme.secondaryAccent
        case .countdown:
            return theme.accent
        case .stopwatch:
            return Color.cyan
        case .calendar:
            return Color.accentColor
        }
    }

    private var dialProgress: Double {
        switch productivityEngine.activeItem {
        case .pomodoro:
            let config = productivityEngine.pomodoro.configuration
            let totalSeconds: Int = switch productivityEngine.pomodoro.phase {
            case .focus: Int(config.focusDuration)
            case .shortBreak: Int(config.shortBreakDuration)
            case .longBreak: Int(config.longBreakDuration)
            }
            let total = max(1, totalSeconds)
            let elapsed = total - productivityEngine.pomodoro.remainingSeconds
            return min(max(Double(elapsed) / Double(total), 0), 1)
        case .countdown:
            let total = max(1, productivityEngine.countdown.configuredSeconds)
            let elapsed = total - productivityEngine.countdown.remainingSeconds
            return min(max(Double(elapsed) / Double(total), 0), 1)
        case .stopwatch:
            return Double(productivityEngine.stopwatch.elapsedSeconds % 60) / 60.0
        case .calendar:
            return productivityEngine.nextEvent == nil ? 0 : 1
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            HStack(spacing: 0) {
                timerStudioColumn
                    .frame(width: 280)
                    .background(.quaternary.opacity(0.18))

                Divider()

                queueAndStatsColumn
            }
        }
        .frame(width: 720, height: 540)
        .preferredColorScheme(preferences.appTheme.colorScheme)
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            ModuleIconBadge(module: .productivity, size: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text("Focus Studio")
                    .font(.headline)
                Text("Timers, tasks, and daily focus momentum")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("Break Reminders", isOn: $preferences.breakRemindersEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: preferences.breakRemindersEnabled) { _, enabled in
                    productivityEngine.breakRemindersEnabled = enabled
                }

            Button("Done") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.accent)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - Left Column: Precision Timer Dial

    private var timerStudioColumn: some View {
        VStack(spacing: 18) {
            Picker("Active Notch Item", selection: Binding(
                get: { productivityEngine.activeItem },
                set: { productivityEngine.selectItem($0) }
            )) {
                ForEach(ProductivityItemKind.allCases, id: \.self) { item in
                    Image(systemName: item.systemImage)
                        .help(item.label)
                        .tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ZStack {
                Circle()
                    .stroke(.primary.opacity(0.08), lineWidth: 10)

                Circle()
                    .trim(from: 0, to: max(0.02, dialProgress))
                    .stroke(
                        activeDialAccent,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(DS.Motion.standard, value: dialProgress)

                VStack(spacing: 4) {
                    Text(dialSubtitle.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(activeDialAccent)

                    Text(dialPrimaryText)
                        .font(.system(size: 32, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)

                    if productivityEngine.activeItem == .calendar, let title = productivityEngine.nextEvent?.title {
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .frame(maxWidth: 130)
                    }
                }
            }
            .frame(width: 176, height: 176)
            .padding(.vertical, 6)

            timerControls

            if productivityEngine.activeItem == .countdown {
                HStack(spacing: 6) {
                    ForEach(CustomCountdownTimer.presetMinutes, id: \.self) { mins in
                        Button("\(mins)m") {
                            productivityEngine.countdown.setDuration(minutes: mins)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "rectangle.topthird.inset.filled")
                    .foregroundStyle(activeDialAccent)
                Text("Active item mirrors to the notch")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.35), in: Capsule())
        }
        .padding(20)
    }

    private var dialSubtitle: String {
        switch productivityEngine.activeItem {
        case .pomodoro: productivityEngine.pomodoro.phase.label
        case .countdown: "Countdown"
        case .stopwatch: "Stopwatch"
        case .calendar: "Next Event"
        }
    }

    private var dialPrimaryText: String {
        switch productivityEngine.activeItem {
        case .pomodoro: productivityEngine.pomodoro.formattedRemaining
        case .countdown: productivityEngine.countdown.formattedRemaining
        case .stopwatch: productivityEngine.stopwatch.formattedElapsed
        case .calendar: productivityEngine.nextEvent != nil ? productivityEngine.countdownText : "Clear"
        }
    }

    @ViewBuilder
    private var timerControls: some View {
        switch productivityEngine.activeItem {
        case .pomodoro:
            HStack(spacing: 10) {
                Button {
                    productivityEngine.pomodoro.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .clipShape(Circle())
                .help("Reset Pomodoro")

                Button {
                    productivityEngine.pomodoro.toggleStartPause()
                } label: {
                    Label(
                        productivityEngine.pomodoro.runState == .running ? "Pause" : "Focus",
                        systemImage: productivityEngine.pomodoro.runState == .running ? "pause.fill" : "play.fill"
                    )
                    .frame(minWidth: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(activeDialAccent)
                .controlSize(.large)

                Button {
                    productivityEngine.pomodoro.skipPhase()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .clipShape(Circle())
                .help("Skip phase")
            }

        case .countdown:
            HStack(spacing: 10) {
                Button {
                    productivityEngine.countdown.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .clipShape(Circle())

                Button {
                    productivityEngine.countdown.toggleStartPause()
                } label: {
                    Label(
                        productivityEngine.countdown.isRunning ? "Pause" : "Start",
                        systemImage: productivityEngine.countdown.isRunning ? "pause.fill" : "play.fill"
                    )
                    .frame(minWidth: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(activeDialAccent)
                .controlSize(.large)
            }

        case .stopwatch:
            HStack(spacing: 10) {
                Button {
                    productivityEngine.stopwatch.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .clipShape(Circle())

                Button {
                    productivityEngine.stopwatch.toggleStartPause()
                } label: {
                    Label(
                        productivityEngine.stopwatch.isRunning ? "Pause" : "Start",
                        systemImage: productivityEngine.stopwatch.isRunning ? "pause.fill" : "play.fill"
                    )
                    .frame(minWidth: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(activeDialAccent)
                .controlSize(.large)
            }

        case .calendar:
            if productivityEngine.calendarPermission.userMessage != nil {
                Button("Open Calendar Settings") {
                    productivityEngine.openCalendarPrivacySettings()
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text(productivityEngine.nextEvent == nil ? "No more meetings today" : "Read-only EventKit sync")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Right Column: Daily Progress, Focus Queue, Session Log

    private var queueAndStatsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                dailyProgressStrip

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Focus Queue")
                            .font(.headline)
                        Spacer()
                        Text("\(tasks.filter { !$0.isCompleted }.count) remaining")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 8) {
                        TextField("Add a task for this session…", text: $newTaskTitle)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addTask)

                        Button("Add", action: addTask)
                            .buttonStyle(.borderedProminent)
                            .tint(theme.accent)
                            .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if tasks.isEmpty {
                        Text("Add a quick checklist item to keep on track between takes.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        VStack(spacing: 4) {
                            ForEach(tasks) { task in
                                HStack(spacing: 10) {
                                    Button {
                                        task.isCompleted.toggle()
                                        task.completedAt = task.isCompleted ? .now : nil
                                        try? modelContext.save()
                                    } label: {
                                        Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 15))
                                            .foregroundStyle(task.isCompleted ? theme.secondaryAccent : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(task.isCompleted ? "Mark incomplete" : "Mark complete")

                                    Text(task.title)
                                        .strikethrough(task.isCompleted)
                                        .foregroundStyle(task.isCompleted ? .secondary : .primary)

                                    Spacer()

                                    Button(role: .destructive) {
                                        modelContext.delete(task)
                                        try? modelContext.save()
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Delete task")
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Recent Sessions")
                        .font(.headline)

                    if sessions.isEmpty {
                        Text("Completed Pomodoro intervals appear here automatically.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(sessions.prefix(5)) { session in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(session.phase == .focus ? theme.accent : theme.secondaryAccent)
                                    .frame(width: 7, height: 7)
                                Text(session.phase.label)
                                    .font(.callout)
                                Spacer()
                                Text("\(max(1, session.durationSeconds / 60)) min")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                Text(session.completedAt, style: .time)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private var dailyProgressStrip: some View {
        let goalFraction = min(1.0, Double(completedToday) / Double(max(1, preferences.dailyFocusGoal)))

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today's Momentum")
                        .font(.subheadline.bold())
                    Text("\(completedToday) of \(preferences.dailyFocusGoal) sessions · \(focusMinutesToday) min focused")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(theme.accent)
                    Text("\(streakDays)d")
                        .font(.callout.bold().monospacedDigit())
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(theme.surfaceTint, in: Capsule())

                Stepper("", value: $preferences.dailyFocusGoal, in: 1...20)
                    .labelsHidden()
                    .controlSize(.small)
                    .accessibilityLabel("Daily focus goal")
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.08))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [theme.accent, theme.secondaryAccent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, proxy.size.width * goalFraction))
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func addTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelContext.insert(QuickTask(title: trimmed))
        try? modelContext.save()
        newTaskTitle = ""
    }
}
