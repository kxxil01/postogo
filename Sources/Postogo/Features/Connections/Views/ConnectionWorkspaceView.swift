import SwiftUI

struct ConnectionWorkspaceView: View {
    let connection: ConnectionProfile
    @ObservedObject var store: ConnectionWorkspaceStore
    @State private var expandedSchemas: Set<String> = []
    @State private var expandedFunctionSchemas: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider()
            HStack(alignment: .top, spacing: 24) {
                schemaExplorer
                    .frame(minWidth: 320, idealWidth: 420, maxWidth: 500)
                Divider()
                VStack(spacing: 16) {
                    tableInspector
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .textBackgroundColor))
        .task {
            await store.loadSchemasIfNeeded()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(connection.name)
                .font(.title)
                .fontWeight(.semibold)
            Text("\(connection.username) @ \(connection.host.isEmpty ? "?" : connection.host):\(connection.port)")
                .foregroundStyle(.secondary)
        }
    }

    private var schemaExplorer: some View {
        VStack(alignment: .leading, spacing: 24) {
            // MARK: - Queries Section
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Queries", systemImage: "terminal")
                        .font(.headline)
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $store.queryText)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 100)
                        .border(Color.secondary.opacity(0.3), width: 1)
                        .background(Color(nsColor: .textBackgroundColor))

                    HStack {
                        Button {
                            Task { await store.runCurrentQuery() }
                        } label: {
                            Label("Run", systemImage: "play.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isRunningQuery)

                        if store.isRunningQuery {
                            ProgressView()
                                .controlSize(.small)
                        }

                        Spacer()
                    }
                }
            }

            Divider()

            // MARK: - Tables Section
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Tables", systemImage: "tablecells")
                        .font(.headline)
                    Spacer()
                    if store.isLoadingSchemas {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            Task { await store.loadSchemas() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .help("Refresh schemas")
                    }
                }

                if let error = store.schemaError {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                }

                schemaListContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            Divider()

            // MARK: - Functions Section
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Functions", systemImage: "gearshape.2")
                        .font(.headline)
                    Spacer()
                    if store.isLoadingFunctions {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            Task { await store.loadFunctions() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .help("Refresh functions")
                    }
                }

                if let error = store.functionError {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                }

                functionListContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .onChange(of: store.selectedSchemaName) { name in
            guard let name else {
                expandedSchemas.removeAll()
                return
            }
            expandedSchemas = [name]
        }
        .onChange(of: store.schemas) { schemas in
            if let selected = store.selectedSchemaName, schemas.contains(where: { $0.name == selected }) {
                expandedSchemas = [selected]
            } else if let first = schemas.first?.name {
                expandedSchemas = [first]
            } else {
                expandedSchemas.removeAll()
            }
        }
        .onChange(of: store.functions) { functions in
            if functions.isEmpty {
                expandedFunctionSchemas.removeAll()
            } else if expandedFunctionSchemas.isEmpty, let firstSchema = functions.first?.schema {
                expandedFunctionSchemas.insert(firstSchema)
            }
        }
    }

    private var schemaListContent: some View {
        Group {
            if store.schemas.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No schemas discovered.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Refresh or adjust permissions to load schema metadata.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                List {
                    ForEach(store.schemas) { schema in
                        DisclosureGroup(isExpanded: schemaExpansionBinding(for: schema.name)) {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(schema.tables) { table in
                                    Button {
                                        Task { await store.selectTable(table) }
                                    } label: {
                                        tableRow(for: table)
                                    }
                                    .buttonStyle(.plain)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(store.selectedTable?.id == table.id ? Color.accentColor.opacity(0.15) : Color.clear)
                                    )
                                }
                            }
                            .padding(.leading, 4)
                            .padding(.vertical, 4)
                        } label: {
                            HStack {
                                Text(schema.displayName)
                                    .fontWeight(store.selectedSchemaName == schema.name ? .semibold : .regular)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer()
                                Text("\(schema.tables.count)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private var functionListContent: some View {
        Group {
            if store.isLoadingFunctions && store.functions.isEmpty {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Loading functions…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if store.functions.isEmpty {
                Text("No user-defined functions detected.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                List {
                    ForEach(groupedFunctions, id: \.schema) { group in
                        DisclosureGroup(isExpanded: functionExpansionBinding(for: group.schema)) {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(group.functions) { function in
                                    functionRow(for: function)
                                }
                            }
                            .padding(.leading, 4)
                            .padding(.vertical, 4)
                        } label: {
                            Text(group.schema.isEmpty ? "(default)" : group.schema)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private var groupedFunctions: [(schema: String, functions: [DatabaseFunction])]
    {
        Dictionary(grouping: store.functions, by: { $0.schema })
            .map { key, value in
                (
                    schema: key,
                    functions: value.sorted { lhs, rhs in
                        lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                    }
                )
            }
            .sorted { lhs, rhs in
                lhs.schema.localizedCaseInsensitiveCompare(rhs.schema) == .orderedAscending
            }
    }

    @ViewBuilder
    private func tableRow(for table: DatabaseTable) -> some View {
        HStack(spacing: 8) {
            Image(systemName: table.kind.iconName)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(table.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("\(table.columnCount) columns")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(table.kind.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func functionRow(for function: DatabaseFunction) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(function.name)
                .font(.callout)
                .fontWeight(.semibold)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(formattedSignature(for: function))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.secondary.opacity(0.1))
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formattedSignature(for function: DatabaseFunction) -> String {
        let arguments = function.argumentTypes.trimmingCharacters(in: .whitespacesAndNewlines)
        let renderedArguments = arguments.isEmpty ? "()" : "(\(arguments))"
        return "\(function.name)\(renderedArguments) → \(function.returnType)"
    }

    private func schemaExpansionBinding(for schemaName: String) -> Binding<Bool> {
        Binding<Bool>(
            get: { expandedSchemas.contains(schemaName) },
            set: { expanded in
                if expanded {
                    expandedSchemas = [schemaName]
                    Task { await store.selectSchema(named: schemaName) }
                } else {
                    expandedSchemas.remove(schemaName)
                }
            }
        )
    }

    private func functionExpansionBinding(for schemaName: String) -> Binding<Bool> {
        Binding<Bool>(
            get: { expandedFunctionSchemas.contains(schemaName) },
            set: { expanded in
                if expanded {
                    expandedFunctionSchemas.insert(schemaName)
                } else {
                    expandedFunctionSchemas.remove(schemaName)
                }
            }
        )
    }

    private var tableInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Table Inspector", systemImage: "tablecells")
                    .font(.headline)
                if store.isLoadingTable {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                if let table = store.selectedTable {
                    Button {
                        Task { await store.selectTable(table) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Refresh table metadata")
                }
            }

            if let error = store.tableError {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            if let table = store.selectedTable, let details = store.tableDetails {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(table.schema).\(table.name)")
                        .font(.title3)
                        .fontWeight(.semibold)
                    Text("\(details.columns.count) columns")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TableColumnsView(columns: details.columns)

                    if !details.sampleRows.isEmpty {
                        SampleRowsView(
                            columns: details.columns.map { $0.name },
                            rows: details.sampleRows,
                            pagination: store.tablePagination,
                            isLoading: store.isLoadingTable,
                            onPrevious: {
                                Task { await store.loadPreviousTablePage() }
                            },
                            onNext: {
                                Task { await store.loadNextTablePage() }
                            },
                            onExportCSV: {
                                store.exportSampleRows(as: .csv)
                            },
                            onExportJSON: {
                                store.exportSampleRows(as: .json)
                            }
                        )
                    } else {
                        Text("No sample rows available.")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                }
            } else if store.selectedTable != nil {
                Text("Loading table metadata…")
                    .foregroundStyle(.secondary)
            } else {
                Text("Select a table to view columns and sample rows.")
                    .foregroundStyle(.secondary)
            }
        }
    }

}
