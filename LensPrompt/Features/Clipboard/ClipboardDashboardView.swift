import SwiftUI

struct ClipboardDashboardView: View {
    @Environment(\.dismiss) private var dismiss

    let preferences: UserPreferences
    let clipboardEngine: ClipboardManagerEngine

    @State private var filter: ClipboardFilter = .all
    @State private var searchQuery = ""

    private var visibleEntries: [ClipboardEntry] {
        clipboardEngine.filteredEntries(filter: filter, searchQuery: searchQuery)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Clipboard Manager", systemImage: "doc.on.clipboard")
                    .font(.title3.weight(.semibold))
                Spacer()
                if !clipboardEngine.entries.isEmpty {
                    Button("Clear History", role: .destructive) {
                        clipboardEngine.clearHistory(keepFavorites: true)
                    }
                    .controlSize(.small)
                }
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    TextField("Search clipboard history…", text: $searchQuery)
                        .textFieldStyle(.roundedBorder)

                    Picker("Filter", selection: $filter) {
                        ForEach(ClipboardFilter.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 220)
                }

                if visibleEntries.isEmpty {
                    ContentUnavailableView {
                        Label("No Clipboard Entries", systemImage: "doc.on.clipboard")
                    } description: {
                        Text("Copied text and links will appear here while Clipboard Manager is enabled. Password-manager secrets are automatically skipped.")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(visibleEntries) { entry in
                        HStack(spacing: 10) {
                            Image(systemName: entry.isLink ? "link" : "text.alignleft")
                                .foregroundStyle(entry.isLink ? Color.accentColor : .secondary)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.content)
                                    .font(.callout)
                                    .lineLimit(2)
                                Text(entry.copiedAt, style: .time)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button {
                                clipboardEngine.toggleFavorite(id: entry.id)
                            } label: {
                                Image(systemName: entry.isFavorite ? "star.fill" : "star")
                                    .foregroundStyle(entry.isFavorite ? .yellow : .secondary)
                            }
                            .buttonStyle(.plain)

                            Button {
                                clipboardEngine.copyToPasteboard(entry)
                            } label: {
                                Image(systemName: "doc.on.doc")
                            }
                            .buttonStyle(.plain)
                            .help("Copy to clipboard")

                            Button(role: .destructive) {
                                clipboardEngine.removeEntry(id: entry.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 3)
                    }
                    .listStyle(.inset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(18)
        }
        .frame(width: 600, height: 480)
        .preferredColorScheme(preferences.appTheme.colorScheme)
    }
}
