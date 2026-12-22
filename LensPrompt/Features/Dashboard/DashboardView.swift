import SwiftData
import SwiftUI

enum DashboardFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case favorites = "Favorites"
    case recent = "Recent"

    var id: String { rawValue }
}

struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Script.updatedAt, order: .reverse) private var scripts: [Script]

    let notchEngine: NotchEngine

    @State private var selectedScriptID: UUID?
    @State private var filter: DashboardFilter = .all
    @State private var searchText = ""
    @State private var isImporterPresented = false
    @State private var importErrorMessage: String?
    @State private var renamingScript: Script?
    @State private var renameDraft = ""
    @State private var isProductivityDashboardPresented = false
    @State private var isFileShelfDashboardPresented = false
    @State private var isClipboardDashboardPresented = false

    private var filteredScripts: [Script] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let base: [Script] = switch filter {
        case .all:
            scripts
        case .favorites:
            scripts.filter(\.isFavorite)
        case .recent:
            scripts
                .filter { $0.lastOpenedAt != nil }
                .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
        }

        guard !query.isEmpty else { return base }
        return base.filter { script in
            script.title.lowercased().contains(query) ||
            script.body.lowercased().contains(query)
        }
    }

    private var selectedScript: Script? {
        guard let selectedScriptID else { return nil }
        return scripts.first { $0.id == selectedScriptID }
    }

    var body: some View {
        NavigationSplitView {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 360)
        } detail: {
            if let script = selectedScript {
                ScriptEditorView(
                    script: script,
                    notchEngine: notchEngine,
                    onRename: { beginRename(script) },
                    onDelete: { deleteScript(script) }
                )
                .id(script.id)
            } else {
                emptyDetailView
            }
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search scripts")
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: ScriptImportService.supportedContentTypes,
            allowsMultipleSelection: true
        ) { result in
            handleImportResult(result)
        }
        .alert("Rename Script", isPresented: Binding(
            get: { renamingScript != nil },
            set: { if !$0 { renamingScript = nil } }
        )) {
            TextField("Script title", text: $renameDraft)
            Button("Cancel", role: .cancel) {
                renamingScript = nil
            }
            Button("Rename") {
                if let script = renamingScript {
                    ScriptStorageService.renameScript(script, to: renameDraft, in: modelContext)
                    notchEngine.syncActiveScriptBody(for: script)
                }
                renamingScript = nil
            }
        }
        .alert("Import Failed", isPresented: Binding(
            get: { importErrorMessage != nil },
            set: { if !$0 { importErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {
                importErrorMessage = nil
            }
        } message: {
            Text(importErrorMessage ?? "")
        }
        .sheet(isPresented: $isProductivityDashboardPresented) {
            ProductivityDashboardView(
                preferences: notchEngine.preferences,
                productivityEngine: notchEngine.productivityEngine
            )
        }
        .sheet(isPresented: $isFileShelfDashboardPresented) {
            FileShelfDashboardView(
                preferences: notchEngine.preferences,
                fileShelfEngine: notchEngine.fileShelfEngine
            )
        }
        .sheet(isPresented: $isClipboardDashboardPresented) {
            ClipboardDashboardView(
                preferences: notchEngine.preferences,
                clipboardEngine: notchEngine.clipboardEngine
            )
        }
        .onAppear {
            if selectedScriptID == nil {
                selectedScriptID = scripts.first?.id
            }
            if !notchEngine.isVisible {
                notchEngine.show()
            }
        }
    }

    private var sidebarContent: some View {
        VStack(spacing: 0) {
            Picker("Filter", selection: $filter) {
                ForEach(DashboardFilter.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if filteredScripts.isEmpty {
                ContentUnavailableView {
                    Label(
                        searchText.isEmpty ? "No Scripts" : "No Matches",
                        systemImage: searchText.isEmpty ? "doc.text" : "magnifyingglass"
                    )
                } description: {
                    Text(
                        searchText.isEmpty
                        ? "Create a new script or import a TXT or Markdown file."
                        : "Try a different search term."
                    )
                }
                .frame(maxHeight: .infinity)
            } else {
                List(selection: $selectedScriptID) {
                    ForEach(filteredScripts) { script in
                        ScriptSidebarRow(
                            script: script,
                            isActiveInPrompter: notchEngine.activeScriptID == script.id && notchEngine.isVisible,
                            onToggleFavorite: {
                                ScriptStorageService.toggleFavorite(script, in: modelContext)
                            }
                        )
                        .tag(script.id)
                        .contextMenu {
                            Button("Start Prompter", systemImage: "play.fill") {
                                selectedScriptID = script.id
                                notchEngine.startPrompter(for: script, in: modelContext)
                            }

                            Divider()

                            Button("Rename…", systemImage: "pencil") {
                                beginRename(script)
                            }

                            Button(
                                script.isFavorite ? "Remove from Favorites" : "Add to Favorites",
                                systemImage: script.isFavorite ? "star.slash" : "star"
                            ) {
                                ScriptStorageService.toggleFavorite(script, in: modelContext)
                            }

                            Divider()

                            Button("Delete", systemImage: "trash", role: .destructive) {
                                deleteScript(script)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }

            Divider()

            modulesSidebarPanel
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    createNewScript()
                } label: {
                    Label("New Script", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
                .help("Create a new script (⌘N)")

                Button {
                    isImporterPresented = true
                } label: {
                    Label("Import", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("i", modifiers: .command)
                .help("Import TXT or Markdown files (⌘I)")
                .accessibilityLabel("Import TXT or Markdown script")

                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Open Settings (⌘,)")
                .accessibilityLabel("Open Settings")

                Button {
                    notchEngine.toggleVisibility()
                } label: {
                    Label(
                        notchEngine.isVisible ? "Hide Notch" : "Show Notch",
                        systemImage: notchEngine.isVisible ? "rectangle.topthird.inset.filled" : "macwindow.on.rectangle"
                    )
                }
                .help("Show or hide the notch overlay (\(GlobalHotkeyAction.toggleVisibility.displayShortcut))")
                .accessibilityLabel(notchEngine.isVisible ? "Hide notch overlay" : "Show notch overlay")
            }
        }
    }

    private var modulesSidebarPanel: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("MODULES")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                SettingsLink {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Configure modules in Settings")
            }
            .padding(.bottom, 2)

            moduleDockRow(
                module: .handGestures,
                isOn: Binding(
                    get: { notchEngine.preferences.handGesturesEnabled },
                    set: { notchEngine.setHandGesturesEnabled($0) }
                )
            )
            if notchEngine.preferences.handGesturesEnabled,
               notchEngine.handGestureEngine.permissionState.userMessage != nil {
                permissionFixButton("Camera denied — Open Settings") {
                    notchEngine.handGestureEngine.openCameraPrivacySettings()
                }
            }

            moduleDockRow(
                module: .music,
                isOn: Binding(
                    get: { notchEngine.preferences.musicModuleEnabled },
                    set: { notchEngine.setMusicModuleEnabled($0) }
                )
            )
            if notchEngine.preferences.musicModuleEnabled,
               case .permissionDenied = notchEngine.musicEngine.state {
                permissionFixButton("Automation denied — Open Settings") {
                    notchEngine.musicEngine.openAutomationSettings()
                }
            }

            moduleDockRow(
                module: .productivity,
                isOn: Binding(
                    get: { notchEngine.preferences.productivityModuleEnabled },
                    set: { notchEngine.setProductivityModuleEnabled($0) }
                ),
                onOpenDashboard: notchEngine.preferences.productivityModuleEnabled ? {
                    isProductivityDashboardPresented = true
                } : nil
            )
            if notchEngine.preferences.productivityModuleEnabled,
               notchEngine.productivityEngine.calendarPermission.userMessage != nil {
                permissionFixButton("Calendar denied — Open Settings") {
                    notchEngine.productivityEngine.openCalendarPrivacySettings()
                }
            }

            moduleDockRow(
                module: .fileShelf,
                isOn: Binding(
                    get: { notchEngine.preferences.fileShelfEnabled },
                    set: { notchEngine.setFileShelfEnabled($0) }
                ),
                onOpenDashboard: notchEngine.preferences.fileShelfEnabled ? {
                    isFileShelfDashboardPresented = true
                } : nil
            )

            moduleDockRow(
                module: .clipboard,
                isOn: Binding(
                    get: { notchEngine.preferences.clipboardEnabled },
                    set: { notchEngine.setClipboardEnabled($0) }
                ),
                onOpenDashboard: notchEngine.preferences.clipboardEnabled ? {
                    isClipboardDashboardPresented = true
                } : nil
            )

            moduleDockRow(
                module: .systemMonitor,
                isOn: Binding(
                    get: { notchEngine.preferences.systemMonitorEnabled },
                    set: { notchEngine.setSystemMonitorEnabled($0) }
                )
            )

            moduleDockRow(
                module: .weather,
                isOn: Binding(
                    get: { notchEngine.preferences.weatherEnabled },
                    set: { notchEngine.setWeatherEnabled($0) }
                )
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func permissionFixButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
        .buttonStyle(.plain)
        .padding(.leading, 28)
    }

    private func moduleDockRow(
        module: ModuleIdentifier,
        isOn: Binding<Bool>,
        onOpenDashboard: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: 8) {
            ModuleIconBadge(module: module, size: 22)

            Text(module.displayName)
                .font(.callout)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let onOpenDashboard {
                Button(action: onOpenDashboard) {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DS.ModuleIdentity.forModule(module).accent)
                }
                .buttonStyle(.plain)
                .help("Open \(module.displayName) view")
                .accessibilityLabel("Open \(module.displayName)")
            }

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .accessibilityLabel(module.displayName)
        }
    }

    private var emptyDetailView: some View {
        ContentUnavailableView {
            Label("Select or Create a Script", systemImage: "text.viewfinder")
        } description: {
            Text("Write a new script or import a TXT or Markdown file to start prompting.")
        } actions: {
            HStack(spacing: 12) {
                Button("New Script") {
                    createNewScript()
                }
                .buttonStyle(.borderedProminent)

                Button("Import TXT / Markdown") {
                    isImporterPresented = true
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func createNewScript() {
        let script = ScriptStorageService.createScript(in: modelContext)
        filter = .all
        searchText = ""
        selectedScriptID = script.id
    }

    private func beginRename(_ script: Script) {
        renamingScript = script
        renameDraft = script.title
    }

    private func deleteScript(_ script: Script) {
        let deletedID = script.id
        notchEngine.clearActiveScriptIfDeleted(id: deletedID)
        ScriptStorageService.deleteScript(script, in: modelContext)
        if selectedScriptID == deletedID {
            selectedScriptID = scripts.first { $0.id != deletedID }?.id
        }
    }

    private func handleImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var lastImportedID: UUID?
            for url in urls {
                do {
                    let imported = try ScriptImportService.importFile(at: url)
                    let script = ScriptStorageService.createScript(
                        title: imported.title,
                        body: imported.body,
                        in: modelContext
                    )
                    lastImportedID = script.id
                } catch {
                    importErrorMessage = error.localizedDescription
                }
            }
            if let lastImportedID {
                filter = .all
                searchText = ""
                selectedScriptID = lastImportedID
            }
        case .failure(let error):
            importErrorMessage = error.localizedDescription
        }
    }
}

private struct ScriptSidebarRow: View {
    let script: Script
    let isActiveInPrompter: Bool
    let onToggleFavorite: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(script.title.isEmpty ? "Untitled Script" : script.title)
                        .font(.headline)
                        .lineLimit(1)

                    if isActiveInPrompter {
                        Text("ON AIR")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.green, in: Capsule())
                            .help("Currently open in prompter")
                    }
                }

                HStack(spacing: 6) {
                    Text("\(script.wordCount) words · \(script.formattedReadingTime)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if script.savedScrollOffset > 0 {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Color.accentColor.opacity(0.85))
                            .help("Reading position saved")
                    }
                }
            }

            Spacer(minLength: 4)

            Button(action: onToggleFavorite) {
                Image(systemName: script.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 12))
                    .foregroundStyle(script.isFavorite ? .yellow : .secondary.opacity(0.5))
            }
            .buttonStyle(.plain)
            .help(script.isFavorite ? "Unfavorite" : "Favorite")
            .accessibilityLabel(script.isFavorite ? "Remove from favorites" : "Add to favorites")
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(script.title.isEmpty ? "Untitled Script" : script.title), \(script.wordCount) words, \(script.formattedReadingTime)\(script.isFavorite ? ", favorite" : "")")
    }
}
