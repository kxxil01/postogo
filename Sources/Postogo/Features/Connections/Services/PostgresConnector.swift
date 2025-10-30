import Foundation
import Logging
import NIOCore
import NIOPosix
import PostgresNIO

/// Provides async helpers to establish PostgreSQL connections.
actor PostgresConnector {
    private let eventLoopGroup: EventLoopGroup
    private var nextConnectionID: PostgresConnection.ID = 1
    private let logger = Logger(label: "app.postogo.connector")

    init(eventLoopGroup: EventLoopGroup? = nil) {
        if let eventLoopGroup {
            self.eventLoopGroup = eventLoopGroup
        } else {
            self.eventLoopGroup = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        }
    }

    deinit {
        try? eventLoopGroup.syncShutdownGracefully()
    }

    func testConnection(configuration: PostgresConnection.Configuration) async throws {
        let connection = try await PostgresConnection.connect(
            on: eventLoopGroup.next(),
            configuration: configuration,
            id: leaseConnectionID(),
            logger: logger
        )
        try await connection.close()
    }

    func fetchSchemas(configuration: PostgresConnection.Configuration) async throws -> [DatabaseSchema] {
        let connection = try await PostgresConnection.connect(
            on: eventLoopGroup.next(),
            configuration: configuration,
            id: leaseConnectionID(),
            logger: logger
        )

        let sql = """
        SELECT ns.nspname AS schema_name,
               cls.relname AS table_name,
               cls.relkind,
               COUNT(col.attname) FILTER (WHERE col.attnum > 0) AS column_count
        FROM pg_namespace ns
        JOIN pg_class cls ON cls.relnamespace = ns.oid
        LEFT JOIN pg_attribute col ON col.attrelid = cls.oid AND col.attnum > 0 AND NOT col.attisdropped
        WHERE ns.nspname NOT IN ('pg_catalog', 'information_schema')
          AND cls.relkind IN ('r','v','m','f')
        GROUP BY ns.nspname, cls.relname, cls.relkind
        ORDER BY ns.nspname, cls.relname;
        """

        let rows = try await connection.query(PostgresQuery(unsafeSQL: sql), logger: logger).collect()

        var schemas: [String: [DatabaseTable]] = [:]
        for row in rows {
            var schemaName = ""
            var tableName = ""
            var tableType = ""
            var columnCount = 0
            for cell in row {
                switch cell.columnName {
                case "schema_name":
                    schemaName = (try? cell.decode(String.self)) ?? ""
                case "table_name":
                    tableName = (try? cell.decode(String.self)) ?? ""
                case "relkind":
                    if let relkind = try? cell.decode(String.self) {
                        tableType = relkind
                    }
                case "column_count":
                    columnCount = (try? cell.decode(Int.self)) ?? 0
                default:
                    break
                }
            }
            let kind = DatabaseTable.Kind(relKind: tableType)
            let table = DatabaseTable(schema: schemaName, name: tableName, kind: kind, columnCount: columnCount)
            schemas[schemaName, default: []].append(table)
        }

        let orderedSchemas = schemas
            .map { (key: String, tables: [DatabaseTable]) -> DatabaseSchema in
                let sortedTables = tables.sorted { lhs, rhs in
                    lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return DatabaseSchema(name: key, tables: sortedTables)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        try await connection.close()
        return orderedSchemas
    }

    func fetchTableDetails(configuration: PostgresConnection.Configuration, schema: String, table: String, limit: Int = 200, offset: Int = 0) async throws -> TableDetails {
        let connection = try await PostgresConnection.connect(
            on: eventLoopGroup.next(),
            configuration: configuration,
            id: leaseConnectionID(),
            logger: logger
        )

        let columns = try await fetchColumns(connection: connection, schema: schema, table: table)
        let sampleRows = try await fetchSampleRows(connection: connection, schema: schema, table: table, limit: limit, offset: offset)
        try await connection.close()
        return TableDetails(columns: columns, sampleRows: sampleRows)
    }

    func fetchFunctions(configuration: PostgresConnection.Configuration) async throws -> [DatabaseFunction] {
        let connection = try await PostgresConnection.connect(
            on: eventLoopGroup.next(),
            configuration: configuration,
            id: leaseConnectionID(),
            logger: logger
        )

        defer {
            Task {
                try? await connection.close()
            }
        }

        let query: PostgresQuery = """
        SELECT ns.nspname AS schema_name,
               pr.proname AS function_name,
               pg_catalog.pg_get_function_identity_arguments(pr.oid) AS argument_types,
               pg_catalog.pg_get_function_result(pr.oid) AS return_type
        FROM pg_proc pr
        JOIN pg_namespace ns ON ns.oid = pr.pronamespace
        WHERE ns.nspname NOT IN ('pg_catalog', 'information_schema')
        ORDER BY ns.nspname, pr.proname;
        """

        let rows = try await connection.query(query, logger: logger).collect()

        var functions: [DatabaseFunction] = []
        functions.reserveCapacity(rows.count)

        for row in rows {
            var schema = ""
            var name = ""
            var arguments = ""
            var returnType = ""

            for cell in row {
                switch cell.columnName {
                case "schema_name":
                    schema = (try? cell.decode(String.self)) ?? ""
                case "function_name":
                    name = (try? cell.decode(String.self)) ?? ""
                case "argument_types":
                    arguments = (try? cell.decode(String.self)) ?? ""
                case "return_type":
                    returnType = (try? cell.decode(String.self)) ?? ""
                default:
                    break
                }
            }

            let function = DatabaseFunction(
                schema: schema,
                name: name,
                argumentTypes: arguments,
                returnType: returnType
            )
            functions.append(function)
        }

        return functions
    }

    private func fetchColumns(connection: PostgresConnection, schema: String, table: String) async throws -> [TableColumnInfo] {
        let query: PostgresQuery = """
        SELECT a.attname AS column_name,
               pg_catalog.format_type(a.atttypid, a.atttypmod) AS data_type,
               pg_get_expr(def.adbin, def.adrelid) AS default_value,
               a.attnotnull AS not_null
        FROM pg_attribute a
        JOIN pg_class cls ON cls.oid = a.attrelid
        JOIN pg_namespace ns ON ns.oid = cls.relnamespace
        LEFT JOIN pg_attrdef def ON def.adrelid = a.attrelid AND def.adnum = a.attnum
        WHERE ns.nspname = \(schema) AND cls.relname = \(table) AND a.attnum > 0 AND NOT a.attisdropped
        ORDER BY a.attnum;
        """

        let rows = try await connection.query(query, logger: logger).collect()

        return rows.map { row in
            var name = ""
            var type = ""
            var defaultValue: String?
            var notNull = false
            for cell in row {
                switch cell.columnName {
                case "column_name":
                    name = (try? cell.decode(String.self)) ?? ""
                case "data_type":
                    type = (try? cell.decode(String.self)) ?? ""
                case "default_value":
                    defaultValue = try? cell.decode(String.self)
                case "not_null":
                    notNull = (try? cell.decode(Bool.self)) ?? false
                default:
                    break
                }
            }
            return TableColumnInfo(name: name, dataType: type, defaultValue: defaultValue, notNull: notNull)
        }
    }

    private func fetchSampleRows(connection: PostgresConnection, schema: String, table: String, limit: Int, offset: Int) async throws -> [[String?]] {
        let qualified = "\(quotedIdentifier(schema)).\(quotedIdentifier(table))"
        let query: PostgresQuery = "SELECT * FROM \(unescaped: qualified) LIMIT \(limit) OFFSET \(offset)"
        let sequence = try await connection.query(query, logger: logger)
        var rows: [[String?]] = []
        for try await row in sequence {
            rows.append(row.map { try? $0.decode(String.self) })
        }
        return rows
    }

    private func quotedIdentifier(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    func executeQuery(configuration: PostgresConnection.Configuration, sql: String, limit: Int = 200, offset: Int = 0) async throws -> QueryResultSet {
        let trimmedSQL = sql.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSQL.isEmpty else {
            throw QueryExecutionError.emptyStatement
        }

        let connection = try await PostgresConnection.connect(
            on: eventLoopGroup.next(),
            configuration: configuration,
            id: leaseConnectionID(),
            logger: logger
        )

        let sanitizedSQL = trimmedSQL.hasSuffix(";") ? String(trimmedSQL.dropLast()) : trimmedSQL
        let start = Date()
        let query: PostgresQuery = "SELECT * FROM (\(unescaped: sanitizedSQL)) AS postogo_query LIMIT \(limit) OFFSET \(offset)"
        let sequence = try await connection.query(query, logger: logger)
        var columns: [String] = []
        var rows: [[String?]] = []
        for try await row in sequence {
            if columns.isEmpty {
                columns = row.map { $0.columnName }
            }
            var formatted: [String?] = []
            for cell in row {
                formatted.append(try? cell.decode(String.self))
            }
            rows.append(formatted)
        }
        let duration = Date().timeIntervalSince(start)
        try await connection.close()

        return QueryResultSet(sql: sanitizedSQL, columns: columns, rows: rows, executionTime: duration)
    }

    enum QueryExecutionError: LocalizedError {
        case emptyStatement

        var errorDescription: String? {
            switch self {
            case .emptyStatement:
                return "Enter a SQL statement before running."
            }
        }
    }

    private func leaseConnectionID() -> PostgresConnection.ID {
        let id = nextConnectionID
        nextConnectionID &+= 1
        return id
    }
}
