import Foundation

struct DatabaseTable: Identifiable, Hashable {
    enum Kind: String {
        case baseTable
        case view
        case foreign
        case materializedView
        case other

        init(rawValue: String) {
            switch rawValue.uppercased() {
            case "BASE TABLE", "R":
                self = .baseTable
            case "VIEW", "V":
                self = .view
            case "FOREIGN TABLE", "F":
                self = .foreign
            case "MATERIALIZED VIEW", "M":
                self = .materializedView
            default:
                self = .other
            }
        }

        init(relKind: String) {
            switch relKind {
            case "r":
                self = .baseTable
            case "v":
                self = .view
            case "f":
                self = .foreign
            case "m":
                self = .materializedView
            default:
                self = .other
            }
        }

        var displayName: String {
            switch self {
            case .baseTable:
                return "Table"
            case .view:
                return "View"
            case .foreign:
                return "Foreign Table"
            case .materializedView:
                return "Materialized View"
            case .other:
                return "Other"
            }
        }

        var iconName: String {
            switch self {
            case .baseTable:
                return "tablecells"
            case .view:
                return "eyeglasses"
            case .foreign:
                return "arrow.left.arrow.right"
            case .materializedView:
                return "sparkles"
            case .other:
                return "square.grid.2x2"
            }
        }
    }

    let id: String
    var schema: String
    var name: String
    var kind: Kind
    var columnCount: Int

    init(schema: String, name: String, kind: Kind, columnCount: Int) {
        self.schema = schema
        self.name = name
        self.kind = kind
        self.columnCount = columnCount
        self.id = "\(schema).\(name)"
    }
}

struct DatabaseSchema: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var tables: [DatabaseTable]

    var displayName: String {
        name.isEmpty ? "(default)" : name
    }
}

struct QueryResultSet: Identifiable {
    let id = UUID()
    var sql: String
    var columns: [String]
    var rows: [[String?]]
    var executionTime: TimeInterval
}

struct QueryHistoryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var sql: String
    var executedAt: Date
    var executionTime: TimeInterval

    init(id: UUID = UUID(), sql: String, executedAt: Date, executionTime: TimeInterval) {
        self.id = id
        self.sql = sql
        self.executedAt = executedAt
        self.executionTime = executionTime
    }
}

struct TableColumnInfo: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var dataType: String
    var defaultValue: String?
    var notNull: Bool
}

struct TableDetails: Identifiable, Hashable {
    let id = UUID()
    var columns: [TableColumnInfo]
    var sampleRows: [[String?]]
}

struct DatabaseFunction: Identifiable, Hashable {
    let id = UUID()
    var schema: String
    var name: String
    var argumentTypes: String
    var returnType: String

    var signature: String {
        let args = argumentTypes.isEmpty ? "" : argumentTypes
        return "\(name)(\(args)) → \(returnType)"
    }

    var schemaQualifiedName: String {
        "\(schema).\(name)"
    }
}
