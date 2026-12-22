import SwiftUI

/// Spotlight-inspired Master-Detail Command Inspector for Clipboard History.
/// Fast searchable feed on the left, full content preview and one-click actions on the right.
struct ClipboardDashboardView: View {
    @Environment(\.dismiss) private var dismiss

    let preferences: UserPreferences
    let clipboardEngine: ClipboardManagerEngine

    @State private var filter: ClipboardFilter = .all
    @State private var searchQuery = ""
    @State private var selectedEntryID: UUID?
    @State private var copiedFeedbackID: UUID?

    private let theme = DS.ModuleIdentity.forModule(.clipboard)

    private var visibleEntries: [ClipboardEntry] {
        clipboardEngine.filteredEntries(filter: filter, searchQuery: searchQuery)
    }

    private var selectedEntry: ClipboardEntry? {
        if let selectedEntryID, let match = visibleEntries.first(where: { $0.id == selectedEntryID }) {
            return match
        }
        return visibleEntries.first
    }

    var body: some View {
        VStack(spacing: 0) {
            commandSearchHeader
            Divider()

            if visibleEntries.isEmpty {
                ContentUnavailableView {
                    Label("No Clipboard Entries", systemImage: "doc.on.clipboard")
                } description: {
                    Text("Copied text and links appear here automatically while Clipboard Manager is on. Password-manager secrets are skipped.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    snippetFeedList
                        .frame(width: 270)

                    Divider()

                    if let entry = selectedEntry {
                        snippetInspectorPane(entry)
                    } else {
                        ContentUnavailableView("Select an Entry", systemImage: "doc.text.magnifyingglass")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .frame(width: 680, height: 480)
        .preferredColorScheme(preferences.appTheme.colorScheme)
        .onAppear {
            if selectedEntryID == nil {
                selectedEntryID = visibleEntries.first?.id
            }
        }
    }

    private var commandSearchHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ModuleIconBadge(module: .clipboard, size: 26)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search clipboard history…", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.callout)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                if !clipboardEngine.entries.isEmpty {
                    Button("Clear", role: .destructive) {
                        clipboardEngine.clearHistory(keepFavorites: true)
                    }
                    .controlSize(.small)
                }

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accent)
                .keyboardShortcut(.defaultAction)
            }

            HStack(spacing: 6) {
                ForEach(ClipboardFilter.allCases) { item in
                    let isSelected = filter == item
                    Button {
                        withAnimation(DS.Motion.quick) {
                            filter = item
                        }
                    } label: {
                        Text(item.rawValue)
                            .font(.caption.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .white : .primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(isSelected ? theme.accent : Color.primary.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Text("\(visibleEntries.count) items")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var snippetFeedList: some View {
        List(visibleEntries, selection: $selectedEntryID) { entry in
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: entry.isLink ? "link" : "text.alignleft")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(entry.isLink ? theme.accent : .secondary)
                    .frame(width: 18, height: 18)
                    .background(
                        entry.isLink ? theme.surfaceTint : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    )
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.content)
                        .font(.callout)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Text(entry.copiedAt, style: .time)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if entry.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.yellow)
                        }
                    }
                }
            }
            .padding(.vertical, 3)
            .tag(entry.id)
        }
        .listStyle(.sidebar)
    }

    private func snippetInspectorPane(_ entry: ClipboardEntry) -> some View {
        let wordCount = entry.content.split(whereSeparator: \.isWhitespace).count
        let didCopy = copiedFeedbackID == entry.id

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    entry.isLink ? "Link" : "Text Snippet",
                    systemImage: entry.isLink ? "link" : "doc.plaintext"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(theme.surfaceTint, in: Capsule())

                Spacer()

                Text("\(entry.content.count) chars · \(wordCount) words")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                Text(entry.content)
                    .font(entry.isLink ? .system(.callout, design: .monospaced) : .body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    clipboardEngine.copyToPasteboard(entry)
                    withAnimation(DS.Motion.quick) {
                        copiedFeedbackID = entry.id
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.4))
                        if copiedFeedbackID == entry.id {
                            withAnimation(DS.Motion.quick) {
                                copiedFeedbackID = nil
                            }
                        }
                    }
                } label: {
                    Label(
                        didCopy ? "Copied to Clipboard" : "Copy to Clipboard",
                        systemImage: didCopy ? "checkmark.circle.fill" : "doc.on.doc"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(didCopy ? .green : theme.accent)
                .controlSize(.large)

                Button {
                    clipboardEngine.toggleFavorite(id: entry.id)
                } label: {
                    Image(systemName: entry.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(entry.isFavorite ? .yellow : .primary)
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(.bordered)
                .help(entry.isFavorite ? "Unpin snippet" : "Pin snippet")

                Button(role: .destructive) {
                    clipboardEngine.removeEntry(id: entry.id)
                    selectedEntryID = visibleEntries.first(where: { $0.id != entry.id })?.id
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(.bordered)
                .help("Delete snippet")
            }
        }
        .padding(18)
    }
}
