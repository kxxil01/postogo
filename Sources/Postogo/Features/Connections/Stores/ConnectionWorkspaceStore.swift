import Foundation
import AppKit
import UniformTypeIdentifiers

@MainActor
final class ConnectionWorkspaceStore: ObservableObject {
    let profileID: ConnectionProfile.ID
    private let connectionStore: ConnectionStore
    private let connector = PostgresConnector()

    @Published private(set) var schemas: [DatabaseSchema] = []
    @Published var selectedSchemaName: String?
    @Published var isLoadingSchemas = false
    @Published var schemaError: String?

    @Published var selectedTable: DatabaseTable?
    @Published private(set) var tableDetails: TableDetails?
    @Published var isLoadingTable = false
    @Published var tableError: String?
    @Published private(set) var tablePagination = Pagination(page: 0, pageSize: 50)

    @Published var queryText: String {
        didSet {
            if hasInitializedQueryText, queryText != oldValue {
                onQueryTextChange(queryText)
            }
        }
    }

    private func reconcileSelectedSchema() {
        let availableSchemas = Set(schemas.map { $0.name })
        if let selectedSchemaName, availableSchemas.contains(selectedSchemaName) {
            return
        }
        selectedSchemaName = schemas.first?.name
    }
    @Published private(set) var queryResult: QueryResultSet?
    @Published private(set) var queryHistory: [QueryHistoryEntry] = []
    @Published var isRunningQuery = false
    @Published var queryError: String?
    @Published private(set) var queryPagination = Pagination(page: 0, pageSize: 200)

    @Published private(set) var functions: [DatabaseFunction] = []
    @Published var isLoadingFunctions = false
    @Published var functionError: String?

    private var onQueryTextChange: (String) -> Void
    private var onQueryHistoryChange: ([QueryHistoryEntry]) -> Void
    private var hasInitializedQueryText = false
    private let maxHistoryEntries = 50

    init(
        profileID: ConnectionProfile.ID,
        connectionStore: ConnectionStore,
        initialQueryText: String = "SELECT 1;",
        initialHistory: [QueryHistoryEntry] = [],
        onQueryTextChange: @escaping (String) -> Void = { _ in },
        onQueryHistoryChange: @escaping ([QueryHistoryEntry]) -> Void = { _ in }
    ) {
        self.profileID = profileID
        self.connectionStore = connectionStore
        self.onQueryTextChange = onQueryTextChange
        self.onQueryHistoryChange = onQueryHistoryChange
        self.queryText = initialQueryText
        self.queryHistory = Array(initialHistory.prefix(maxHistoryEntries))
        self.selectedSchemaName = nil
        self.hasInitializedQueryText = true
    }

    func loadSchemasIfNeeded() async {
        guard schemas.isEmpty, !isLoadingSchemas else { return }
        await loadSchemas()
    }

    func loadFunctionsIfNeeded() async {
        guard functions.isEmpty, !isLoadingFunctions else { return }
        await loadFunctions()
    }

    func loadSchemas() async {
        guard !isLoadingSchemas else { return }
        isLoadingSchemas = true
        schemaError = nil
        defer { isLoadingSchemas = false }

        do {
            let configuration = try connectionStore.configurationForWorkspace(id: profileID)
            schemas = try await connector.fetchSchemas(configuration: configuration)
            reconcileSelectedSchema()
            if let current = selectedTable,
               let refreshed = schemas.flatMap({ $0.tables }).first(where: { $0.id == current.id }) {
                await selectTable(refreshed, resetPage: false)
            } else if selectedTable == nil {
                if let schemaName = selectedSchemaName,
                   let schema = schemas.first(where: { $0.name == schemaName }),
                   let firstTable = schema.tables.first {
                    await selectTable(firstTable, resetPage: true)
                } else if let firstSchema = schemas.first,
                          let firstTable = firstSchema.tables.first {
                    selectedSchemaName = firstSchema.name
                    await selectTable(firstTable, resetPage: true)
                } else {
                    selectedTable = nil
                    tableDetails = nil
                }
            }
        } catch {
            schemaError = error.localizedDescription
        }
    }

    func selectSchema(named name: String) async {
        let previous = selectedSchemaName
        selectedSchemaName = name
        if previous == name, selectedTable != nil {
            return
        }
        if let schema = schemas.first(where: { $0.name == name }), let firstTable = schema.tables.first {
            await selectTable(firstTable, resetPage: true)
        } else {
            selectedTable = nil
            tableDetails = nil
            tableError = nil
            tablePagination = tablePagination.reset()
        }
    }

    func selectTable(_ table: DatabaseTable, resetPage: Bool = true) async {
        selectedTable = table
        selectedSchemaName = table.schema
        if resetPage {
            tablePagination = tablePagination.reset()
        }
        isLoadingTable = true
        tableError = nil
        tableDetails = nil
        defer { isLoadingTable = false }

        do {
            let configuration = try connectionStore.configurationForWorkspace(id: profileID)
            tableDetails = try await connector.fetchTableDetails(
                configuration: configuration,
                schema: table.schema,
                table: table.name,
                limit: tablePagination.pageSize,
                offset: tablePagination.offset
            )
        } catch {
            tableError = error.localizedDescription
        }
    }

    func loadNextTablePage() async {
        guard let table = selectedTable, tableDetails != nil else { return }
        guard !isLoadingTable else { return }
        tablePagination = tablePagination.nextPage()
        await selectTable(table, resetPage: false)
    }

    func loadPreviousTablePage() async {
        guard let table = selectedTable, tablePagination.page > 0 else { return }
        guard !isLoadingTable else { return }
        tablePagination = tablePagination.previousPage()
        await selectTable(table, resetPage: false)
    }

    func runCurrentQuery(resetPage: Bool = true) async {
        let sql = queryText
        guard !sql.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            queryError = PostgresConnector.QueryExecutionError.emptyStatement.localizedDescription
            return
        }

        if resetPage {
            queryPagination = queryPagination.reset()
            queryResult = nil
        }
        guard !isRunningQuery else { return }
        isRunningQuery = true
        queryError = nil
        defer { isRunningQuery = false }

        do {
            let configuration = try connectionStore.configurationForWorkspace(id: profileID)
            let result = try await connector.executeQuery(
                configuration: configuration,
                sql: sql,
                limit: queryPagination.pageSize,
                offset: queryPagination.offset
            )
            queryResult = result
            let entry = QueryHistoryEntry(sql: sql, executedAt: Date(), executionTime: result.executionTime)
            appendToHistory(entry)
        } catch {
            queryError = error.localizedDescription
        }
    }

    func nextQueryPage() async {
        guard queryResult != nil else { return }
        guard !isRunningQuery else { return }
        queryPagination = queryPagination.nextPage()
        await runCurrentQuery(resetPage: false)
    }

    func previousQueryPage() async {
        guard queryPagination.page > 0 else { return }
        guard !isRunningQuery else { return }
        queryPagination = queryPagination.previousPage()
        await runCurrentQuery(resetPage: false)
    }

    func resetPagination() {
        tablePagination = tablePagination.reset()
        queryPagination = queryPagination.reset()
    }

    func applyHistoryEntry(_ entry: QueryHistoryEntry) {
        queryPagination = queryPagination.reset()
        queryText = entry.sql
    }

    func runHistoryEntry(_ entry: QueryHistoryEntry) async {
        applyHistoryEntry(entry)
        await runCurrentQuery()
    }

    func exportSampleRows(as format: ExportFormat) {
        guard let details = tableDetails, !details.sampleRows.isEmpty else { return }
        let schema = selectedTable?.schema ?? "schema"
        let name = selectedTable?.name ?? "table"
        let suggested = "\(schema)_\(name)_page\(tablePagination.page + 1)"
        do {
            try export(
                columns: details.columns.map { $0.name },
                rows: details.sampleRows,
                suggestedName: suggested,
                format: format
            )
        } catch {
            tableError = error.localizedDescription
        }
    }

    func exportQueryResult(as format: ExportFormat) {
        guard let result = queryResult, !result.rows.isEmpty else { return }
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let suggested = "query_\(timestamp)"
        do {
            try export(
                columns: result.columns,
                rows: result.rows,
                suggestedName: suggested,
                format: format
            )
        } catch {
            queryError = error.localizedDescription
        }
    }

    private func appendToHistory(_ entry: QueryHistoryEntry) {
        queryHistory.removeAll(where: { $0.sql == entry.sql })
        queryHistory.insert(entry, at: 0)
        if queryHistory.count > maxHistoryEntries {
            queryHistory = Array(queryHistory.prefix(maxHistoryEntries))
        }
        onQueryHistoryChange(queryHistory)
    }

    func loadFunctions() async {
        guard !isLoadingFunctions else { return }
        isLoadingFunctions = true
        functionError = nil
        defer { isLoadingFunctions = false }

        do {
            let configuration = try connectionStore.configurationForWorkspace(id: profileID)
            functions = try await connector.fetchFunctions(configuration: configuration)
        } catch {
            functionError = error.localizedDescription
        }
    }

    private func export(columns: [String], rows: [[String?]], suggestedName: String, format: ExportFormat) throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = suggestedName + format.fileExtension

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let data = try format.encode(columns: columns, rows: rows)
        try data.write(to: url, options: .atomic)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

struct Pagination: Equatable {
    var page: Int
    var pageSize: Int

    var offset: Int { page * pageSize }

    func nextPage() -> Pagination {
        Pagination(page: page + 1, pageSize: pageSize)
    }

    func previousPage() -> Pagination {
        Pagination(page: max(page - 1, 0), pageSize: pageSize)
    }

    func reset() -> Pagination {
        Pagination(page: 0, pageSize: pageSize)
    }
}

enum ExportFormat {
    case csv
    case json

    var fileExtension: String {
        switch self {
        case .csv:
            return ".csv"
        case .json:
            return ".json"
        }
    }

    var contentType: UTType {
        switch self {
        case .csv:
            if #available(macOS 12.0, *) {
                return .commaSeparatedText
            } else {
                return .plainText
            }
        case .json:
            return .json
        }
    }

    func encode(columns: [String], rows: [[String?]]) throws -> Data {
        switch self {
        case .csv:
            var lines: [String] = []
            lines.append(columns.joined(separator: ","))
            for row in rows {
                let fields = columns.indices.map { index -> String in
                    guard index < row.count, let value = row[index] else { return "" }
                    let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
                    if escaped.contains(where: { ",\"\n\r".contains($0) }) {
                        return "\"\(escaped)\""
                    }
                    return escaped
                }
                lines.append(fields.joined(separator: ","))
            }
            return Data(lines.joined(separator: "\n").utf8)
        case .json:
            let objects = rows.map { row -> [String: Any] in
                var dict: [String: Any] = [:]
                for (index, column) in columns.enumerated() {
                    let value = index < row.count ? row[index] : nil
                    dict[column] = value ?? NSNull()
                }
                return dict
            }
            return try JSONSerialization.data(withJSONObject: objects, options: [.prettyPrinted])
        }
    }
}
