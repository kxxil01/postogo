import AppKit
import SwiftUI

@main
struct PostogoApp: App {
    private let persistence: AppPersistence
    @StateObject private var connectionStore: ConnectionStore
    private let restoredState: AppPersistence.State

    init() {
        let persistence = AppPersistence()
        let restoredState = persistence.state
        self.persistence = persistence
        self.restoredState = restoredState
        let store = ConnectionStore(
            persistence: persistence,
            saved: restoredState.savedConnections,
            recents: restoredState.recentConnections
        )
        _connectionStore = StateObject(wrappedValue: store)

        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                store: connectionStore,
                persistence: persistence,
                initialOpenWorkspaces: restoredState.openWorkspaceIDs,
                initialWorkspaceQueries: restoredState.workspaceQueryText,
                initialWorkspaceHistories: restoredState.workspaceQueryHistory
            )
        }
        .windowToolbarStyle(.unifiedCompact)
    }
}

private struct ContentView: View {
    @ObservedObject var store: ConnectionStore
    let persistence: AppPersistence

    @State private var connectTargetID: ConnectionProfile.ID?
    @State private var editorConfig: EditorConfig?
    @State private var deletionTarget: ConnectionProfile?
    @State private var isShowingDeleteConfirmation = false

    @State private var openWorkspaceIDs: [ConnectionProfile.ID]
    @State private var selectedWorkspaceID: ConnectionProfile.ID?
    @State private var workspaceStores: [ConnectionProfile.ID: ConnectionWorkspaceStore]
    @State private var workspaceQueryTexts: [ConnectionProfile.ID: String]
    @State private var workspaceQueryHistories: [ConnectionProfile.ID: [QueryHistoryEntry]]
    @State private var hasRestoredWorkspaces = false

    init(
        store: ConnectionStore,
        persistence: AppPersistence,
        initialOpenWorkspaces: [ConnectionProfile.ID],
        initialWorkspaceQueries: [ConnectionProfile.ID: String],
        initialWorkspaceHistories: [ConnectionProfile.ID: [QueryHistoryEntry]]
    ) {
        self.store = store
        self.persistence = persistence
        let validWorkspaces = initialOpenWorkspaces.filter { store.profile(for: $0) != nil }
        let filteredQueries = initialWorkspaceQueries.filter { validWorkspaces.contains($0.key) }
        let filteredHistories = initialWorkspaceHistories.filter { validWorkspaces.contains($0.key) }

        _openWorkspaceIDs = State(initialValue: validWorkspaces)
        _selectedWorkspaceID = State(initialValue: validWorkspaces.first)
        _workspaceStores = State(initialValue: [:])
        _workspaceQueryTexts = State(initialValue: filteredQueries)
        _workspaceQueryHistories = State(initialValue: filteredHistories)
        _connectTargetID = State(initialValue: nil)
        _editorConfig = State(initialValue: nil)
        _deletionTarget = State(initialValue: nil)
        _isShowingDeleteConfirmation = State(initialValue: false)
        _hasRestoredWorkspaces = State(initialValue: false)
    }

    var body: some View {
        content
        .task { await restoreWorkspacesIfNeeded() }
        .sheet(isPresented: connectSheetBinding, onDismiss: { connectTargetID = nil }) {
            connectSheet
        }
        .sheet(item: $editorConfig) { config in
            ConnectionEditorView(
                mode: config.mode,
                profile: config.profile,
                onSave: { updated in
                    store.save(updated)
                    editorConfig = nil
                },
                onCancel: {
                    editorConfig = nil
                }
            )
        }
        .alert("Delete Connection?", isPresented: $isShowingDeleteConfirmation, presenting: deletionTarget) { target in
            Button("Delete", role: .destructive) {
                performDeletion(target)
            }
            Button("Cancel", role: .cancel) { }
        } message: { target in
            Text("This will remove \(target.name) from your saved connections.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.saved.isEmpty && openWorkspaceIDs.isEmpty {
            WelcomeDetail(onCreateConnection: startCreatingConnection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !workspaceItems.isEmpty, let activeWorkspace = activeWorkspaceItem {
            ConnectionWorkspaceView(connection: activeWorkspace.profile, store: activeWorkspace.store)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom) {
                    workspaceControls(for: activeWorkspace.profile)
                }
        } else {
            connectionsHome
        }
    }

    private var connectionLibrary: some View {
        ConnectionListView(
            store: store,
            onConnect: presentConnectSheet,
            onDisconnect: disconnect,
            onToggleFavorite: { store.toggleFavorite(for: $0.id) },
            onEdit: startEditing,
            onDelete: requestDeletion
        )
        .frame(maxHeight: .infinity)
    }

    private var emptyWorkspacePlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
            Text("Connect to a server to open a workspace tab.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var activeWorkspaceItem: WorkspaceItem? {
        guard let selected = selectedWorkspaceID else {
            return workspaceItems.first
        }
        return workspaceItems.first(where: { $0.profile.id == selected }) ?? workspaceItems.first
    }

    private var connectionsHome: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connections")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Organize favorites, folders, and credentials before connecting.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            connectionLibrary
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack {
                Spacer()
                Button(action: startCreatingConnection) {
                    Label("New Connection", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
    }

    @ViewBuilder
    private func workspaceControls(for profile: ConnectionProfile) -> some View {
        HStack(spacing: 12) {
            Button {
                closeWorkspace(profile)
            } label: {
                Label("Connections", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                disconnect(profile)
            } label: {
                Label("Disconnect", systemImage: "eject")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
    }

    @ViewBuilder
    private var connectSheet: some View {
        if let target = connectTarget {
            ConnectionAuthSheet(
                profile: target,
                onSubmit: { password in
                    let sanitizedPassword = password.isEmpty ? nil : password
                    connectTargetID = nil
                    connectImmediately(target, passwordOverride: sanitizedPassword)
                }
            )
        } else {
            ProgressView()
                .padding()
        }
    }

    @MainActor
    private func restoreWorkspacesIfNeeded() async {
        guard !hasRestoredWorkspaces else { return }
        hasRestoredWorkspaces = true

        openWorkspaceIDs.removeAll { store.profile(for: $0) == nil }
        workspaceQueryTexts = workspaceQueryTexts.filter { openWorkspaceIDs.contains($0.key) }
        workspaceQueryHistories = workspaceQueryHistories.filter { openWorkspaceIDs.contains($0.key) }

        for id in openWorkspaceIDs {
            ensureWorkspaceStore(for: id)
        }

        persistWorkspaceState()
    }

    private func startCreatingConnection() {
        let profile = ConnectionProfile(
            name: "New Connection",
            host: "",
            port: 5432,
            database: "postgres",
            username: NSUserName()
        )
        editorConfig = EditorConfig(mode: .create, profile: profile)
    }

    private func presentConnectSheet(for connection: ConnectionProfile) {
        if connection.requiresPasswordPrompt {
            connectTargetID = connection.id
        } else {
            connectTargetID = nil
            connectImmediately(connection)
        }
    }

    private func connectImmediately(_ connection: ConnectionProfile, passwordOverride: String? = nil) {
        Task {
            let activeProfile = store.profile(for: connection.id) ?? connection
            let state = await store.connect(profile: activeProfile, password: passwordOverride)
            if case .connected = state {
                await MainActor.run {
                    openWorkspace(for: connection.id)
                }
            }
        }
    }

    private func disconnect(_ connection: ConnectionProfile) {
        store.disconnect(id: connection.id)
        closeWorkspace(connection)
    }

    private func startEditing(_ connection: ConnectionProfile) {
        let latest = store.profile(for: connection.id) ?? connection
        editorConfig = EditorConfig(mode: .edit, profile: latest)
    }

    private func requestDeletion(_ connection: ConnectionProfile) {
        let latest = store.profile(for: connection.id) ?? connection
        deletionTarget = latest
        isShowingDeleteConfirmation = true
    }

    private func performDeletion(_ connection: ConnectionProfile) {
        store.delete(id: connection.id)
        if connectTargetID == connection.id {
            connectTargetID = nil
        }
        closeWorkspace(connection)
        deletionTarget = nil
        isShowingDeleteConfirmation = false
    }

    private var connectTarget: ConnectionProfile? {
        guard let connectTargetID else { return nil }
        return store.profile(for: connectTargetID)
    }

    private var connectSheetBinding: Binding<Bool> {
        Binding(
            get: { connectTargetID != nil },
            set: { newValue in
                if !newValue {
                    connectTargetID = nil
                }
            }
        )
    }

    private func openWorkspace(for id: ConnectionProfile.ID) {
        if !openWorkspaceIDs.contains(id) {
            openWorkspaceIDs.append(id)
        }
        ensureWorkspaceStore(for: id)
        selectedWorkspaceID = id
        persistWorkspaceState()
    }

    private func closeWorkspace(_ connection: ConnectionProfile) {
        openWorkspaceIDs.removeAll { $0 == connection.id }
        workspaceStores.removeValue(forKey: connection.id)
        workspaceQueryTexts.removeValue(forKey: connection.id)
        workspaceQueryHistories.removeValue(forKey: connection.id)
        if selectedWorkspaceID == connection.id {
            selectedWorkspaceID = openWorkspaceIDs.last
        }
        persistWorkspaceState()
    }

    private func ensureWorkspaceStore(for id: ConnectionProfile.ID) {
        guard workspaceStores[id] == nil, let profile = store.profile(for: id) else { return }
        let initialQuery = workspaceQueryTexts[id] ?? "SELECT 1;"
        let initialHistory = workspaceQueryHistories[id] ?? []
        let workspaceStore = ConnectionWorkspaceStore(
            profileID: profile.id,
            connectionStore: store,
            initialQueryText: initialQuery,
            initialHistory: initialHistory,
            onQueryTextChange: { newText in
                workspaceQueryTexts[id] = newText
                persistWorkspaceState()
            },
            onQueryHistoryChange: { history in
                workspaceQueryHistories[id] = history
                persistWorkspaceState()
            }
        )
        workspaceStores[id] = workspaceStore
        workspaceQueryTexts[id] = workspaceStore.queryText
        workspaceQueryHistories[id] = workspaceStore.queryHistory
    }

    private var workspaceItems: [WorkspaceItem] {
        openWorkspaceIDs.compactMap { id in
            guard let profile = store.profile(for: id), let workspaceStore = workspaceStores[id] else { return nil }
            return WorkspaceItem(profile: profile, store: workspaceStore)
        }
    }

    private func persistWorkspaceState() {
        let filteredQueries = workspaceQueryTexts.filter { openWorkspaceIDs.contains($0.key) }
        if filteredQueries.count != workspaceQueryTexts.count {
            workspaceQueryTexts = filteredQueries
        }
        let filteredHistories = workspaceQueryHistories.filter { openWorkspaceIDs.contains($0.key) }
        if filteredHistories.count != workspaceQueryHistories.count {
            workspaceQueryHistories = filteredHistories
        }
        persistence.updateWorkspaces(
            openWorkspaces: openWorkspaceIDs,
            queryTexts: filteredQueries,
            queryHistories: filteredHistories
        )
    }
}

private struct EditorConfig: Identifiable {
    let mode: ConnectionEditorView.Mode
    var profile: ConnectionProfile
    var id: ConnectionProfile.ID { profile.id }
}

#if DEBUG
private struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        let persistence = AppPersistence(preview: true)
        let store = ConnectionStore(persistence: nil)
        ContentView(
            store: store,
            persistence: persistence,
            initialOpenWorkspaces: [],
            initialWorkspaceQueries: [:],
            initialWorkspaceHistories: [:]
        )
        .frame(width: 900, height: 600)
    }
}
#endif
