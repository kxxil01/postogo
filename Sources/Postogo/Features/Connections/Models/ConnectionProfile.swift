import Foundation

/// Describes a saved PostgreSQL connection configuration.
struct ConnectionProfile: Identifiable, Hashable, Codable {
    enum Authentication: Hashable, Codable {
        case password
        case keychain(item: String)
        case sshTunnel
    }

    enum SSLMode: String, Codable {
        case disable
        case prefer
        case require

        var displayName: String {
            switch self {
            case .disable:
                return "Disabled"
            case .prefer:
                return "Prefer TLS"
            case .require:
                return "Require TLS"
            }
        }

        var usesTLS: Bool { self != .disable }
    }

    let id: UUID
    var name: String
    var host: String
    var port: Int
    var database: String
    var username: String
    var useSSHTunnel: Bool
    var favorite: Bool
    var lastConnectedAt: Date?
    var tags: Set<String>
    var authentication: Authentication
    var connectionString: String?
    var folder: String?
    var embeddedPassword: String?
    var sslMode: SSLMode
    var connectionOptions: [String: String]

    init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = 5432,
        database: String = "postgres",
        username: String,
        useSSHTunnel: Bool = false,
        favorite: Bool = false,
        lastConnectedAt: Date? = nil,
        tags: Set<String> = [],
        authentication: Authentication = .password,
        connectionString: String? = nil,
        folder: String? = nil,
        embeddedPassword: String? = nil,
        sslMode: SSLMode = .disable,
        connectionOptions: [String: String] = [:]
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.database = database
        self.username = username
        self.useSSHTunnel = useSSHTunnel
        self.favorite = favorite
        self.lastConnectedAt = lastConnectedAt
        self.tags = tags
        self.authentication = authentication
        self.connectionString = connectionString
        self.folder = folder
        self.embeddedPassword = embeddedPassword
        self.sslMode = sslMode
        self.connectionOptions = connectionOptions
    }

    init(
        id: UUID = UUID(),
        name: String,
        connectionString: String,
        useSSHTunnel: Bool = false,
        favorite: Bool = false,
        lastConnectedAt: Date? = nil,
        tags: Set<String> = [],
        authentication: Authentication = .password,
        folder: String? = nil
    ) throws {
        let parsed = try PostgresConnectionStringParser.parse(connectionString)
        self.id = id
        self.name = name
        self.host = parsed.host
        self.port = parsed.port ?? 5432
        self.database = parsed.database ?? "postgres"
        self.username = parsed.username ?? "postgres"
        self.useSSHTunnel = useSSHTunnel
        self.favorite = favorite
        self.lastConnectedAt = lastConnectedAt
        self.tags = tags
        self.authentication = authentication
        self.connectionString = connectionString
        self.folder = folder
        self.embeddedPassword = parsed.password
        self.sslMode = parsed.sslMode ?? .disable
        var filteredOptions = parsed.options
        filteredOptions.removeValue(forKey: "sslmode")
        filteredOptions.removeValue(forKey: "host")
        filteredOptions.removeValue(forKey: "port")
        filteredOptions.removeValue(forKey: "user")
        filteredOptions.removeValue(forKey: "password")
        filteredOptions.removeValue(forKey: "dbname")
        filteredOptions.removeValue(forKey: "database")
        self.connectionOptions = filteredOptions
    }
}

extension Array where Element == ConnectionProfile {
    /// Helper that returns connections sorted by last use, newest first.
    var sortedByLastConnected: [ConnectionProfile] {
        sorted { lhs, rhs in
            switch (lhs.lastConnectedAt, rhs.lastConnectedAt) {
            case let (lhs?, rhs?):
                return lhs > rhs
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
    }
}

extension ConnectionProfile {
    var usesConnectionString: Bool { connectionString != nil }
    var hasEmbeddedPassword: Bool { (embeddedPassword?.isEmpty == false) }
    var requiresPasswordPrompt: Bool {
        switch authentication {
        case .password, .sshTunnel:
            return !hasEmbeddedPassword
        case .keychain:
            return false
        }
    }

    var resolvedDatabase: String? {
        database.isEmpty ? nil : database
    }

    var inputTypeDescription: String {
        usesConnectionString ? "Connection String" : "Manual Settings"
    }

    var sanitizedConnectionString: String? {
        guard let connectionString else { return nil }
        guard let password = embeddedPassword, !password.isEmpty else { return connectionString }
        return connectionString.replacingOccurrences(of: password, with: "••••")
    }

    var usesTLS: Bool { sslMode.usesTLS }
}
