import SwiftUI

struct ConnectionListView: View {
    @ObservedObject var store: ConnectionStore
    var onConnect: (ConnectionProfile) -> Void
    var onDisconnect: (ConnectionProfile) -> Void
    var onToggleFavorite: (ConnectionProfile) -> Void
    var onEdit: (ConnectionProfile) -> Void
    var onDelete: (ConnectionProfile) -> Void

    var body: some View {
        List {
            ForEach(folderGroups) { group in
                Section(header: Text(group.displayName).font(.headline)) {
                    ForEach(group.connections) { connection in
                        connectionRow(connection)
                    }
                }
            }
        }
        .listStyle(.inset)
    }

    @ViewBuilder
    private func connectionRow(_ connection: ConnectionProfile) -> some View {
        let state = store.state(for: connection.id)

        ConnectionListRow(
            connection: connection,
            state: state,
            onConnect: { onConnect(connection) },
            onDisconnect: { onDisconnect(connection) },
            onToggleFavorite: { onToggleFavorite(connection) },
            onEdit: { onEdit(connection) },
            onDelete: { onDelete(connection) }
        )
    }
}

private extension ConnectionListView {
    struct FolderGroup: Identifiable {
        let id: String
        let name: String?
        var connections: [ConnectionProfile]

        var displayName: String {
            name ?? "Connections"
        }
    }

    private var folderGroups: [FolderGroup] {
        let grouped = Dictionary(grouping: store.saved) { profile -> String in
            let trimmed = profile.folder?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed
        }

        let sortedKeys = grouped.keys.sorted { lhs, rhs in
            let lhsEmpty = lhs.isEmpty
            let rhsEmpty = rhs.isEmpty
            if lhsEmpty != rhsEmpty {
                return !lhsEmpty
            }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }

        return sortedKeys.map { key in
            let connections = (grouped[key] ?? []).sorted(by: sortConnectionsWithinFolder)
            let display = key.isEmpty ? nil : (grouped[key]?.first?.folder?.trimmingCharacters(in: .whitespacesAndNewlines) ?? key)
            let identifier = key.isEmpty ? "ungrouped" : key
            return FolderGroup(id: identifier, name: display, connections: connections)
        }
    }

    private func sortConnectionsWithinFolder(_ lhs: ConnectionProfile, _ rhs: ConnectionProfile) -> Bool {
        if lhs.favorite != rhs.favorite {
            return lhs.favorite && !rhs.favorite
        }
        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}

private struct ConnectionListRow: View {
    let connection: ConnectionProfile
    let state: ConnectionState
    var onConnect: () -> Void
    var onDisconnect: () -> Void
    var onToggleFavorite: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: connection.favorite ? "star.fill" : "server.rack")
                    .foregroundStyle(iconColor)
                    .font(.system(size: 20, weight: .medium))

                VStack(alignment: .leading, spacing: 4) {
                    Text(connection.name)
                        .font(.headline)
                    Text(detailsLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                ConnectionStatusBadge(state: state)

                if case .connected = state {
                    Button("Disconnect") {
                        onDisconnect()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Button("Connect") {
                        onConnect()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }

                    Button {
                        onToggleFavorite()
                    } label: {
                        Label(connection.favorite ? "Remove Favorite" : "Add to Favorites", systemImage: connection.favorite ? "star.slash" : "star")
                    }

                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 22, height: 22)
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .controlSize(.small)
                .menuIndicator(.hidden)
            }

            if !connection.tags.isEmpty {
                TagList(tags: connection.tags)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if case .connected = state {
                onDisconnect()
            } else {
                onConnect()
            }
        }
        .contextMenu {
            Button {
                onConnect()
            } label: {
                Label("Connect", systemImage: "bolt.fill")
            }

            if case .connected = state {
                Button {
                    onDisconnect()
                } label: {
                    Label("Disconnect", systemImage: "bolt.slash")
                }
            }

            Button {
                onEdit()
            } label: {
                Label("Edit", systemImage: "pencil")
            }

            Button {
                onToggleFavorite()
            } label: {
                Label(connection.favorite ? "Remove Favorite" : "Add to Favorites", systemImage: connection.favorite ? "star.slash" : "star")
            }

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                onToggleFavorite()
            } label: {
                Label(connection.favorite ? "Unfavorite" : "Favorite", systemImage: connection.favorite ? "star.slash" : "star")
            }
            .tint(.yellow)
        }
    }

    private var iconColor: Color {
        connection.favorite ? .yellow : .accentColor
    }

    private var detailsLine: String {
        let username = connection.username.isEmpty ? "postgres" : connection.username
        let host = connection.host.isEmpty ? "Configure host…" : connection.host
        return "\(username) @ \(host):\(connection.port)"
    }
}

private struct TagList: View {
    let tags: Set<String>

    var body: some View {
        HStack(spacing: 8) {
            ForEach(tags.sorted(), id: \.self) { tag in
                Text(tag)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
            }
        }
    }
}

private struct ConnectionStatusBadge: View {
    let state: ConnectionState

    var body: some View {
        switch state {
        case .idle:
            Label("Idle", systemImage: "circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .connecting:
            HStack(spacing: 4) {
                ProgressView()
                    .controlSize(.small)
                Text("Connecting…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case let .connected(date):
            Label(date.formatted(date: .abbreviated, time: .shortened), systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
