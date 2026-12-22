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
        VStack(spacing: 0) {
            TextField("Script Title", text: $script.title)
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .semibold))
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 12)
                .accessibilityLabel("Script title")
                .onChange(of: script.title) { _, _ in
                    scheduleAutosave()
                }

            Divider()

            TextEditor(text: $script.body)
                .font(.system(size: 16))
                .lineSpacing(6)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .accessibilityLabel("Script text editor")
                .onChange(of: script.body) { _, _ in
                    scheduleAutosave()
                }

            Divider()

            statusBar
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
        HStack(spacing: 16) {
            Label("\(script.wordCount) words", systemImage: "textformat.size")
            Label(script.formattedReadingTime, systemImage: "clock")

            if script.savedScrollOffset > 0 {
                Label("Position saved", systemImage: "bookmark.fill")
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 5) {
                Image(systemName: isSaving ? "arrow.trianglehead.2.clockwise" : "checkmark.circle.fill")
                    .foregroundStyle(isSaving ? Color.secondary : Color.green.opacity(0.85))
                Text(isSaving ? "Saving…" : "Saved")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }

    private var scriptCoachPopover: some View {
        let report = assistant.analyzeScript(script.body)
        return VStack(alignment: .leading, spacing: 10) {
            Label("On-Device Script Coach", systemImage: "sparkles")
                .font(.headline)

            Text(report.feedbackSummary)
                .font(.callout)
                .foregroundStyle(.secondary)

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    Text("Sentences").foregroundStyle(.secondary)
                    Text("\(report.sentenceCount)").monospacedDigit()
                }
                GridRow {
                    Text("Avg words / sentence").foregroundStyle(.secondary)
                    Text(String(format: "%.1f", report.averageWordsPerSentence)).monospacedDigit()
                }
                GridRow {
                    Text("Long sentences (>24w)").foregroundStyle(.secondary)
                    Text("\(report.longSentenceCount)").monospacedDigit()
                }
                GridRow {
                    Text("Filler words").foregroundStyle(.secondary)
                    Text("\(report.totalFillerWords)").monospacedDigit()
                }
            }
            .font(.caption)

            if !report.keyPoints.isEmpty {
                Divider()
                Text("Opening Key Points")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(report.keyPoints.enumerated()), id: \.offset) { _, point in
                    Text("• \(point)")
                        .font(.caption2)
                        .lineLimit(2)
                }
            }
        }
        .padding(16)
        .frame(width: 320)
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
