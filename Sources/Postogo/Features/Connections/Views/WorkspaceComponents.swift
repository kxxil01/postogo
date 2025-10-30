import AppKit
import SwiftUI

struct QueryResultView: View {
    let result: QueryResultSet
    let pagination: Pagination
    let isLoading: Bool
    var onPrevious: () -> Void
    var onNext: () -> Void
    var onExportCSV: () -> Void
    var onExportJSON: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Page \(pagination.page + 1) • Retrieved \(result.rows.count) row(s) in \(String(format: "%.2f", result.executionTime))s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button("Export CSV", action: onExportCSV)
                    Button("Export JSON", action: onExportJSON)
                } label: {
                    Label("Export", systemImage: "square.and.arrow.down")
                }
                .menuStyle(.borderlessButton)

                PaginationControls(
                    pagination: pagination,
                    isLoading: isLoading,
                    canAdvance: result.rows.count >= pagination.pageSize,
                    onPrevious: onPrevious,
                    onNext: onNext
                )
            }

            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 0) {
                    headerRow
                        .background(Color.secondary.opacity(0.1))
                    Divider()
                    ForEach(Array(result.rows.enumerated()), id: \.offset) { index, row in
                        HStack(spacing: 16) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cellValue in
                                Text(cellValue ?? "NULL")
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundStyle(cellValue == nil ? .secondary : .primary)
                                    .frame(minWidth: 100, alignment: .leading)
                            }
                        }
                        .padding(.vertical, 4)
                        if index != result.rows.count - 1 {
                            Divider()
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 240)
            .border(Color.secondary.opacity(0.2), width: 1)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 16) {
            ForEach(Array(result.columns.enumerated()), id: \.offset) { _, column in
                Text(column)
                    .font(.system(.body, design: .monospaced))
                    .fontWeight(.semibold)
                    .frame(minWidth: 100, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }
}

struct TableColumnsView: View {
    let columns: [TableColumnInfo]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Columns")
                .font(.subheadline)
                .fontWeight(.medium)

            if columns.isEmpty {
                Text("No columns detected.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 16) {
                        Text("Name").fontWeight(.semibold).frame(width: 160, alignment: .leading)
                        Text("Type").fontWeight(.semibold).frame(width: 140, alignment: .leading)
                        Text("Default").fontWeight(.semibold).frame(width: 160, alignment: .leading)
                        Text("Not Null").fontWeight(.semibold)
                        Spacer()
                    }
                    .font(.caption)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.12))

                    Divider()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(columns) { column in
                                HStack(spacing: 16) {
                                    Text(column.name)
                                        .frame(width: 160, alignment: .leading)
                                    Text(column.dataType)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 140, alignment: .leading)
                                    Text(column.defaultValue ?? "—")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 160, alignment: .leading)
                                    Image(systemName: column.notNull ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(column.notNull ? .green : .secondary)
                                    Spacer()
                                }
                                .padding(.vertical, 6)
                                Divider()
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                )
            }
        }
    }
}

struct SampleRowsView: View {
    let columns: [String]
    let rows: [[String?]]
    let pagination: Pagination
    let isLoading: Bool
    var onPrevious: () -> Void
    var onNext: () -> Void
    var onExportCSV: () -> Void
    var onExportJSON: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Sample Rows • Page \(pagination.page + 1)")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Menu {
                    Button("Export CSV", action: onExportCSV)
                    Button("Export JSON", action: onExportJSON)
                } label: {
                    Label("Export", systemImage: "square.and.arrow.down")
                }
                .menuStyle(.borderlessButton)

                PaginationControls(
                    pagination: pagination,
                    isLoading: isLoading,
                    canAdvance: rows.count >= pagination.pageSize,
                    onPrevious: onPrevious,
                    onNext: onNext
                )
            }

            if rows.isEmpty {
                Text("No rows returned in sample.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                            .background(Color.secondary.opacity(0.12))
                        Divider()
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            HStack(spacing: 16) {
                                ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                    Text(cell ?? "NULL")
                                        .font(.system(.body, design: .monospaced))
                                        .foregroundStyle(cell == nil ? .secondary : .primary)
                                        .frame(minWidth: 100, alignment: .leading)
                                }
                            }
                            .padding(.vertical, 4)
                            if index != rows.count - 1 {
                                Divider()
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 200)
                .border(Color.secondary.opacity(0.2), width: 1)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(.system(.body, design: .monospaced))
                    .fontWeight(.semibold)
                    .frame(minWidth: 100, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }
}

struct PaginationControls: View {
    let pagination: Pagination
    let isLoading: Bool
    var canAdvance: Bool
    var onPrevious: () -> Void
    var onNext: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onPrevious) {
                Label("Previous", systemImage: "chevron.left")
            }
            .buttonStyle(.bordered)
            .disabled(isLoading || pagination.page == 0)

            Button(action: onNext) {
                Label("Next", systemImage: "chevron.right")
            }
            .buttonStyle(.bordered)
            .disabled(isLoading || !canAdvance)
        }
    }
}

struct QueryHistoryListView: View {
    let entries: [QueryHistoryEntry]
    var onRestore: (QueryHistoryEntry) -> Void
    var onRun: (QueryHistoryEntry) -> Void
    private let maxVisible = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("History")
                .font(.subheadline)
                .fontWeight(.medium)

            ForEach(entries.prefix(maxVisible)) { entry in
                Button {
                    onRestore(entry)
                } label: {
                    HistoryEntryRow(entry: entry)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Run Again") {
                        onRun(entry)
                    }
                    Button("Restore to Editor") {
                        onRestore(entry)
                    }
                    Button("Copy SQL") {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        pasteboard.setString(entry.sql, forType: .string)
                    }
                }
            }

            if entries.count > maxVisible {
                Text("Showing latest \(maxVisible) of \(entries.count) queries.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HistoryEntryRow: View {
    let entry: QueryHistoryEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .foregroundStyle(.secondary)
            Text(entry.sql)
                .lineLimit(1)
                .truncationMode(.tail)
                .font(.system(.body, design: .monospaced))
            Spacer()
            Text(entry.executedAt, style: .time)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(String(format: "%.2fs", entry.executionTime))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

struct WorkspaceItem: Identifiable {
    let profile: ConnectionProfile
    let store: ConnectionWorkspaceStore

    var id: ConnectionProfile.ID { profile.id }
}

struct WorkspaceTabsView: View {
    let workspaces: [WorkspaceItem]
    @Binding var selection: ConnectionProfile.ID?
    var onSelect: (ConnectionProfile) -> Void
    var onClose: (ConnectionProfile) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if workspaces.isEmpty {
                EmptyView()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(workspaces) { item in
                            tab(for: item.profile)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                Divider()
                if let selected = selection, let active = workspaces.first(where: { $0.profile.id == selected }) {
                    ConnectionWorkspaceView(connection: active.profile, store: active.store)
                } else if let first = workspaces.first {
                    ConnectionWorkspaceView(connection: first.profile, store: first.store)
                        .onAppear {
                            selection = first.profile.id
                        }
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func tab(for workspace: ConnectionProfile) -> some View {
        let isSelected = selection == workspace.id
        return Button {
            selection = workspace.id
            onSelect(workspace)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "server.rack")
                Text(workspace.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Button {
                    onClose(workspace)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
