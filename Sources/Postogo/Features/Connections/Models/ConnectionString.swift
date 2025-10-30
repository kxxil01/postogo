import Foundation

enum ConnectionStringError: LocalizedError {
    case invalidFormat
    case unsupportedScheme(String)
    case missingHost

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "The connection string could not be parsed."
        case let .unsupportedScheme(scheme):
            return "Unsupported connection scheme '\(scheme)'. Use postgres:// or postgresql://."
        case .missingHost:
            return "No host could be determined from the connection string."
        }
    }
}

struct ParsedConnectionString {
    let scheme: String
    let username: String?
    let password: String?
    let host: String
    let port: Int?
    let database: String?
    let options: [String: String]
    let sslMode: ConnectionProfile.SSLMode?
}

struct PostgresConnectionStringParser {
    static func parse(_ raw: String) throws -> ParsedConnectionString {
        guard let components = URLComponents(string: raw) else {
            throw ConnectionStringError.invalidFormat
        }

        guard let rawScheme = components.scheme?.lowercased() else {
            throw ConnectionStringError.invalidFormat
        }

        let supportedSchemes = ["postgres", "postgresql"]
        guard supportedSchemes.contains(where: { rawScheme.hasPrefix($0) }) else {
            throw ConnectionStringError.unsupportedScheme(rawScheme)
        }

        let queryItems = components.queryItems ?? []
        var options: [String: String] = [:]
        for item in queryItems {
            guard let value = item.value else { continue }
            options[item.name.lowercased()] = value
        }

        let host = components.host ?? options["host"]
        guard let host else {
            throw ConnectionStringError.missingHost
        }

        let port: Int?
        if let componentPort = components.port {
            port = componentPort
        } else if let optionPort = options["port"], let parsedPort = Int(optionPort) {
            port = parsedPort
        } else {
            port = nil
        }

        let username = components.user ?? options["user"]
        let password = components.password ?? options["password"]

        let database: String?
        if let path = components.path.isEmpty ? nil : components.path {
            let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
            database = trimmed.isEmpty ? nil : trimmed
        } else {
            database = options["dbname"] ?? options["database"]
        }

        let sslMode: ConnectionProfile.SSLMode?
        if rawScheme.contains("ssl") {
            sslMode = .require
        } else if let sslParam = options["sslmode"]?.lowercased() {
            switch sslParam {
            case "disable":
                sslMode = .disable
            case "allow", "prefer":
                sslMode = .prefer
            case "require", "verify-ca", "verify-full":
                sslMode = .require
            default:
                sslMode = nil
            }
        } else {
            sslMode = nil
        }

        return ParsedConnectionString(
            scheme: rawScheme,
            username: username,
            password: password,
            host: host,
            port: port,
            database: database,
            options: options,
            sslMode: sslMode
        )
    }
}
