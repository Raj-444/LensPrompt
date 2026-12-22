import SwiftUI
import UniformTypeIdentifiers

/// Tactile Desk Tray layout: Indigo dashed drop header, category counts,
/// and a visual 3-column draggable card grid with native macOS file icons.
struct FileShelfDashboardView: View {
    @Environment(\.dismiss) private var dismiss

    let preferences: UserPreferences
    let fileShelfEngine: FileShelfEngine

    @State private var selectedCategory: FileShelfCategory = .all
    @State private var searchQuery = ""
    @State private var isDropTargeted = false

    private let theme = DS.ModuleIdentity.forModule(.fileShelf)
    private let gridColumns = [
        GridItem(.adaptive(minimum: 175, maximum: 220), spacing: 12)
    ]

    private var visibleItems: [FileShelfItem] {
        fileShelfEngine.filteredItems(category: selectedCategory, searchQuery: searchQuery)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            VStack(spacing: 14) {
                dropBannerAndSearch
                categoryFilterBar

                if visibleItems.isEmpty {
                    emptyTrayState
                } else {
                    ScrollView {
                        LazyVGrid(columns: gridColumns, spacing: 12) {
                            ForEach(visibleItems) { item in
                                fileTile(item)
                            }
                        }
                        .padding(.bottom, 8)
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 680, height: 520)
        .preferredColorScheme(preferences.appTheme.colorScheme)
        .onAppear {
            fileShelfEngine.refreshAvailability()
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
            guard !matching.isEmpty else { return false }
            for provider in matching {
                Self.loadURL(from: provider) { url in
                    guard let url else { return }
                    Task { @MainActor in
                        fileShelfEngine.addFiles([url])
                    }
                }
            }
            return true
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            ModuleIconBadge(module: .fileShelf, size: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text("File Shelf")
                    .font(.headline)
                Text("Lightweight references only — original files are never moved or deleted")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                fileShelfEngine.refreshAvailability()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Refresh file availability")

            if !fileShelfEngine.isEmpty {
                Button("Clear Shelf", role: .destructive) {
                    fileShelfEngine.clear()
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
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var dropBannerAndSearch: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: isDropTargeted ? "arrow.down.doc.fill" : "tray.and.arrow.down")
                    .foregroundStyle(isDropTargeted ? .white : theme.accent)
                Text(isDropTargeted ? "Release to pin files to shelf" : "Drop files anywhere on this window or the notch")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isDropTargeted ? .white : .secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isDropTargeted ? theme.accent : theme.surfaceTint.opacity(0.6),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        theme.accent.opacity(isDropTargeted ? 1 : 0.45),
                        style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                    )
            )

            TextField("Filter files…", text: $searchQuery)
                .textFieldStyle(.roundedBorder)
                .frame(width: 190)
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(FileShelfCategory.allCases) { category in
                    let selected = selectedCategory == category
                    let count = fileShelfEngine.filteredItems(category: category, searchQuery: "").count
                    Button {
                        withAnimation(DS.Motion.quick) {
                            selectedCategory = category
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(category.label)
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
                            }
                        }
                        .font(.caption.weight(selected ? .semibold : .medium))
                        .foregroundStyle(selected ? .white : .primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            selected ? theme.accent : Color.primary.opacity(0.07),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyTrayState: some View {
        ContentUnavailableView {
            Label(
                fileShelfEngine.isEmpty ? "Your Desk Tray Is Empty" : "No Matching Files",
                systemImage: fileShelfEngine.isEmpty ? "tray.and.arrow.down" : "magnifyingglass"
            )
        } description: {
            Text(
                fileShelfEngine.isEmpty
                ? "Drag PDFs, images, videos, or scripts from Finder to hold quick drag-out references."
                : "Try another category or clear your search filter."
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            theme.surfaceTint.opacity(isDropTargeted ? 0.9 : 0.35),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    theme.accent.opacity(isDropTargeted ? 0.9 : 0.3),
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                )
        )
    }

    private func fileTile(_ item: FileShelfItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)

                Spacer()

                Button {
                    fileShelfEngine.toggleFavorite(id: item.id)
                } label: {
                    Image(systemName: item.isFavorite ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundStyle(item.isFavorite ? .yellow : .secondary)
                }
                .buttonStyle(.plain)
                .help("Favorite")

                Button(role: .destructive) {
                    fileShelfEngine.removeItem(id: item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Remove reference")
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(item.fileName)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    if item.isMissing {
                        Text("Missing")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(.orange.opacity(0.16), in: Capsule())
                    }
                }

                Text(item.url.deletingLastPathComponent().lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Divider()
                .opacity(0.45)

            HStack(spacing: 8) {
                Button {
                    fileShelfEngine.quickLook(item: item)
                } label: {
                    Label("Preview", systemImage: "eye")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(item.isMissing)

                Spacer()

                Button {
                    fileShelfEngine.revealInFinder(item: item)
                } label: {
                    Image(systemName: "folder")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .disabled(item.isMissing)
                .help("Reveal in Finder")

                Button {
                    fileShelfEngine.copyPath(for: item)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("Copy file path")
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(item.isFavorite ? theme.accent.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
    }

    nonisolated private static func loadURL(
        from provider: NSItemProvider,
        completion: @escaping @Sendable (URL?) -> Void
    ) {
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL? = if let data = item as? Data {
                URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                direct
            } else if let nsURL = item as? NSURL {
                nsURL as URL
            } else {
                nil
            }
            completion(url)
        }
    }
}
