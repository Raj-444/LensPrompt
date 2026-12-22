import SwiftData
import SwiftUI

struct ProductivityDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \QuickTask.createdAt, order: .reverse) private var tasks: [QuickTask]
    @Query(sort: \FocusSessionRecord.completedAt, order: .reverse) private var sessions: [FocusSessionRecord]

    @Bindable var preferences: UserPreferences
    let productivityEngine: ProductivityEngine

    @State private var newTaskTitle = ""

    private var completedToday: Int {
        ProductivityStatsCalculator.completedFocusSessionsToday(from: sessions)
    }

    private var focusMinutesToday: Int {
        ProductivityStatsCalculator.focusMinutesToday(from: sessions)
    }

    private var streakDays: Int {
        ProductivityStatsCalculator.currentStreakDays(from: sessions)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    statsRow
                    timersCard
                    quickTasksCard
                    recentSessionsCard
                }
                .padding(20)
            }
        }
        .frame(width: 640, height: 560)
        .preferredColorScheme(preferences.appTheme.colorScheme)
    }

    private var headerBar: some View {
        HStack {
            Label("Productivity Dashboard", systemImage: "timer")
                .font(.title3.weight(.semibold))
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
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var statsRow: some View {
        HStack(spacing: 12) {
            statCard(
                title: "Daily Goal",
                value: "\(completedToday) / \(preferences.dailyFocusGoal)",
                icon: "target",
                tint: .blue
            ) {
                Stepper("", value: $preferences.dailyFocusGoal, in: 1...20)
                    .labelsHidden()
                    .controlSize(.mini)
                    .accessibilityLabel("Daily focus goal")
            }

            statCard(
                title: "Focus Today",
                value: "\(focusMinutesToday) min",
                icon: "clock.fill",
                tint: .green
            )

            statCard(
                title: "Streak",
                value: "\(streakDays) \(streakDays == 1 ? "day" : "days")",
                icon: "flame.fill",
                tint: .orange
            )
        }
    }

    private func statCard<Accessory: View>(
        title: String,
        value: String,
        icon: String,
        tint: Color,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(tint)
                Spacer()
                accessory()
            }
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var timersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Timers")
                    .font(.headline)
                Spacer()
                Picker("Active Notch Item", selection: Binding(
                    get: { productivityEngine.activeItem },
                    set: { productivityEngine.selectItem($0) }
                )) {
                    ForEach(ProductivityItemKind.allCases, id: \.self) { item in
                        Text(item.label).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 340)
            }

            HStack(spacing: 12) {
                // Pomodoro
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pomodoro · \(productivityEngine.pomodoro.phase.label)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(productivityEngine.pomodoro.formattedRemaining)
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                    HStack(spacing: 6) {
                        Button(productivityEngine.pomodoro.runState == .running ? "Pause" : "Start") {
                            productivityEngine.pomodoro.toggleStartPause()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button("Reset") { productivityEngine.pomodoro.reset() }
                            .controlSize(.small)
                        Button("Skip") { productivityEngine.pomodoro.skipPhase() }
                            .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))

                // Custom Countdown
                VStack(alignment: .leading, spacing: 8) {
                    Text("Countdown")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(productivityEngine.countdown.formattedRemaining)
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                    HStack(spacing: 4) {
                        ForEach(CustomCountdownTimer.presetMinutes, id: \.self) { mins in
                            Button("\(mins)m") {
                                productivityEngine.countdown.setDuration(minutes: mins)
                            }
                            .controlSize(.mini)
                        }
                    }
                    HStack(spacing: 6) {
                        Button(productivityEngine.countdown.isRunning ? "Pause" : "Start") {
                            productivityEngine.countdown.toggleStartPause()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button("Reset") { productivityEngine.countdown.reset() }
                            .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))

                // Stopwatch
                VStack(alignment: .leading, spacing: 8) {
                    Text("Stopwatch")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(productivityEngine.stopwatch.formattedElapsed)
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                    HStack(spacing: 6) {
                        Button(productivityEngine.stopwatch.isRunning ? "Pause" : "Start") {
                            productivityEngine.stopwatch.toggleStartPause()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button("Reset") { productivityEngine.stopwatch.reset() }
                            .controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var quickTasksCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Tasks")
                .font(.headline)

            HStack(spacing: 8) {
                TextField("Add a quick task…", text: $newTaskTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addTask)

                Button("Add", action: addTask)
                    .buttonStyle(.borderedProminent)
                    .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if tasks.isEmpty {
                Text("No tasks yet. Add one above to stay focused during your recording session.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(tasks) { task in
                        HStack(spacing: 8) {
                            Button {
                                task.isCompleted.toggle()
                                task.completedAt = task.isCompleted ? .now : nil
                                try? modelContext.save()
                            } label: {
                                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(task.isCompleted ? .green : .secondary)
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
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Delete task")
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var recentSessionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent Focus Sessions")
                .font(.headline)

            if sessions.isEmpty {
                Text("Completed Pomodoro sessions will appear here automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(sessions.prefix(6)) { session in
                    HStack {
                        Label(session.phase.label, systemImage: session.phase == .focus ? "flame.fill" : "cup.and.saucer.fill")
                            .font(.callout)
                        Spacer()
                        Text("\(max(1, session.durationSeconds / 60)) min")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(session.completedAt, style: .time)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func addTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelContext.insert(QuickTask(title: trimmed))
        try? modelContext.save()
        newTaskTitle = ""
    }
}
