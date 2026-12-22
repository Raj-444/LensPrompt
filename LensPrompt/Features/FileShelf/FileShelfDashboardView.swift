import SwiftUI
import UniformTypeIdentifiers

struct FileShelfDashboardView: View {
    @Environment(\.dismiss) private var dismiss

    let preferences: UserPreferences
    let fileShelfEngine: FileShelfEngine

    @State private var selectedCategory: FileShelfCategory = .all
    @State private var searchQuery = ""
    @State private var isDropTargeted = false

    private var visibleItems: [FileShelfItem] {
        fileShelfEngine.filteredItems(category: selectedCategory, searchQuery: searchQuery)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("File Shelf", systemImage: "tray.and.arrow.down.fill")
                    .font(.title3.weight(.semibold))
                Spacer()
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
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    TextField("Search shelved files…", text: $searchQuery)
                        .textFieldStyle(.roundedBorder)

                    Button {
                        fileShelfEngine.refreshAvailability()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Refresh file availability")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FileShelfCategory.allCases) { category in
                            let selected = selectedCategory == category
                            Button {
                                selectedCategory = category
                            } label: {
                                Text(category.label)
                                    .font(.caption.weight(selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .black : .primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(selected ? Color.white : Color.primary.opacity(0.08), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if visibleItems.isEmpty {
                    ContentUnavailableView {
                        Label(
                            fileShelfEngine.isEmpty ? "Drop Files Here" : "No Matching Files",
                            systemImage: "tray.and.arrow.down"
                        )
                    } description: {
                        Text("Drag files from Finder to hold lightweight references. Original files are never moved, copied, or deleted.")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassEffect(
                        isDropTargeted ? .regular.tint(Color.accentColor.opacity(0.3)) : .regular,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                } else {
                    List(visibleItems) { item in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                .resizable()
                                .frame(width: 24, height: 24)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(item.fileName)
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                    if item.isMissing {
                                        Text("Missing")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(.orange.opacity(0.15), in: Capsule())
                                    }
                                }
                                Text(item.url.path)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            HStack(spacing: 6) {
                                Button {
                                    fileShelfEngine.toggleFavorite(id: item.id)
                                } label: {
                                    Image(systemName: item.isFavorite ? "star.fill" : "star")
                                        .foregroundStyle(item.isFavorite ? .yellow : .secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Favorite")

                                Button {
                                    fileShelfEngine.quickLook(item: item)
                                } label: {
                                    Image(systemName: "eye")
                                }
                                .buttonStyle(.plain)
                                .disabled(item.isMissing)
                                .help("QuickLook preview")

                                Button {
                                    fileShelfEngine.revealInFinder(item: item)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .buttonStyle(.plain)
                                .disabled(item.isMissing)
                                .help("Reveal in Finder")

                                Button {
                                    fileShelfEngine.copyPath(for: item)
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.plain)
                                .help("Copy file path")

                                Button(role: .destructive) {
                                    fileShelfEngine.removeItem(id: item.id)
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Remove reference")
                            }
                        }
                        .padding(.vertical, 3)
                        .onDrag {
                            NSItemProvider(object: item.url as NSURL)
                        }
                    }
                    .listStyle(.inset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(18)
        }
        .frame(width: 620, height: 500)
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
