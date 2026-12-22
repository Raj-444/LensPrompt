import SwiftData
import SwiftUI

struct ScriptEditorView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var script: Script
    let notchEngine: NotchEngine
    let onRename: () -> Void
    let onDelete: () -> Void

    @State private var isSaving = false
    @State private var autosaveTask: Task<Void, Never>?
    @State private var isCoachPopoverPresented = false
    private let assistant = LocalScriptAssistantService()

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Untitled Script", text: $script.title)
                        .textFieldStyle(.plain)
                        .font(.system(size: 28, weight: .bold))
                        .padding(.top, 28)
                        .padding(.bottom, 14)
                        .accessibilityLabel("Script title")
                        .onChange(of: script.title) { _, _ in
                            scheduleAutosave()
                        }

                    Divider()
                        .opacity(0.5)

                    TextEditor(text: $script.body)
                        .font(.system(size: 16.5))
                        .lineSpacing(8)
                        .scrollContentBackground(.hidden)
                        .padding(.top, 16)
                        .padding(.bottom, 64)
                        .accessibilityLabel("Script text editor")
                        .onChange(of: script.body) { _, _ in
                            scheduleAutosave()
                        }
                }
                .frame(maxWidth: 740)
                .padding(.horizontal, 32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            statusBar
                .padding(.bottom, 14)
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    ScriptStorageService.toggleFavorite(script, in: modelContext)
                } label: {
                    Label(
                        script.isFavorite ? "Unfavorite" : "Favorite",
                        systemImage: script.isFavorite ? "star.fill" : "star"
                    )
                }
                .tint(script.isFavorite ? .yellow : nil)
                .help(script.isFavorite ? "Remove from Favorites" : "Add to Favorites")

                Button {
                    onRename()
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                .help("Rename script")

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .help("Delete script")

                Button {
                    isCoachPopoverPresented.toggle()
                } label: {
                    Label("Script Coach", systemImage: "sparkles")
                }
                .help("Analyze readability, sentence length, and filler words on-device")
                .popover(isPresented: $isCoachPopoverPresented, arrowEdge: .bottom) {
                    scriptCoachPopover
                }

                Button {
                    flushAutosave()
                    notchEngine.startPrompter(for: script, in: modelContext)
                } label: {
                    Label("Start Prompter", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Open this script in the notch prompter (⌘↩)")
                .accessibilityLabel("Start Prompter")
                .accessibilityHint("Opens this script in the floating notch teleprompter")
            }
        }
        .onDisappear {
            flushAutosave()
        }
    }

    private var statusBar: some View {
        HStack(spacing: 14) {
            Label("\(script.wordCount) words", systemImage: "textformat.size")
            Divider().frame(height: 12)
            Label(script.formattedReadingTime, systemImage: "clock")

            if script.savedScrollOffset > 0 {
                Divider().frame(height: 12)
                Label("Resumes at saved spot", systemImage: "bookmark.fill")
                    .foregroundStyle(Color.accentColor)
            }

            Divider().frame(height: 12)

            HStack(spacing: 5) {
                Image(systemName: isSaving ? "arrow.trianglehead.2.clockwise" : "checkmark.circle.fill")
                    .foregroundStyle(isSaving ? Color.secondary : Color.green)
                Text(isSaving ? "Saving…" : "Saved")
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: Capsule())
    }

    private var scriptCoachPopover: some View {
        let report = assistant.analyzeScript(script.body)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28, height: 28)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("On-Device Script Coach")
                        .font(.headline)
                    Text("Private NaturalLanguage analysis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(report.feedbackSummary)
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.9))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 8) {
                coachMetricPill(
                    label: "Sentences",
                    value: "\(report.sentenceCount)",
                    tint: .secondary
                )
                coachMetricPill(
                    label: "Avg Words",
                    value: String(format: "%.1f", report.averageWordsPerSentence),
                    tint: report.averageWordsPerSentence > 20 ? .orange : .green
                )
                coachMetricPill(
                    label: "Long (>24w)",
                    value: "\(report.longSentenceCount)",
                    tint: report.longSentenceCount > 0 ? .orange : .green
                )
                coachMetricPill(
                    label: "Fillers",
                    value: "\(report.totalFillerWords)",
                    tint: report.totalFillerWords > 2 ? .orange : .green
                )
            }

            if !report.keyPoints.isEmpty {
                Divider()
                Text("Opening Key Points")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(report.keyPoints.enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .top, spacing: 6) {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 5, height: 5)
                                .padding(.top, 5)
                            Text(point)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 350)
    }

    private func coachMetricPill(label: String, value: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.callout.bold().monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func scheduleAutosave() {
        isSaving = true
        autosaveTask?.cancel()
        autosaveTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(350))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            commitSave()
        }
    }

    private func flushAutosave() {
        autosaveTask?.cancel()
        autosaveTask = nil
        if isSaving {
            commitSave()
        }
    }

    private func commitSave() {
        script.updatedAt = .now
        try? modelContext.save()
        notchEngine.syncActiveScriptBody(for: script)
        isSaving = false
    }
}
