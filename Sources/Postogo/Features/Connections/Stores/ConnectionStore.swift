import Combine
import Foundation
import NIOSSL
import PostgresNIO

enum ConnectionState: Equatable {
    case idle
    case connecting
    case connected(Date)
    case failed(String)

    var statusMessage: String {
        switch self {
        case .idle:
            return "Not connected yet."
        case .connecting:
            return "Connecting…"
        case let .connected(date):
            let formatted = date.formatted(date: .abbreviated, time: .shortened)
            return "Connected \(formatted)"
        case let .failed(message):
            return message
        }
    }
}

/// Holds the in-memory state for saved and recent connections.
@MainActor
final class ConnectionStore: ObservableObject {
    @Published private(set) var saved: [ConnectionProfile]
    @Published private(set) var recents: [ConnectionProfile]
    @Published private(set) var states: [ConnectionProfile.ID: ConnectionState]

    private let connector: PostgresConnector
    private let persistence: AppPersistence?
    private var sessionCredentials: [ConnectionProfile.ID: String?]

    init(
        connector: PostgresConnector = PostgresConnector(),
        persistence: AppPersistence? = nil,
        saved: [ConnectionProfile] = [],
        recents: [ConnectionProfile] = []
    ) {
        self.connector = connector
        self.saved = saved
        self.recents = recents
        self.persistence = persistence
        self.sessionCredentials = [:]

        var initialStates: [ConnectionProfile.ID: ConnectionState] = [:]
        for profile in saved + recents {
            if let lastConnected = profile.lastConnectedAt {
                initialStates[profile.id] = .connected(lastConnected)
            } else {
                initialStates[profile.id] = .idle
            }
        }
        self.states = initialStates
        self.saved.sort(by: sortByFolderThenFavoriteThenName)
        self.recents = self.recents.sortedByLastConnected
        persistConnections()
    }

    // MARK: Mutators

    func save(_ profile: ConnectionProfile) {
        let currentState = states[profile.id]

        if let index = saved.firstIndex(where: { $0.id == profile.id }) {
            saved[index] = profile
        } else {
            saved.insert(profile, at: 0)
        }
        saved.sort(by: sortByFolderThenFavoriteThenName)

        if let recentIndex = recents.firstIndex(where: { $0.id == profile.id }) {
            recents[recentIndex] = profile
        }

        states[profile.id] = currentState ?? .idle
        persistConnections()
    }

    func delete(id: ConnectionProfile.ID) {
        saved.removeAll(where: { $0.id == id })
        recents.removeAll(where: { $0.id == id })
        states.removeValue(forKey: id)
        sessionCredentials.removeValue(forKey: id)
        persistConnections()
    }

    func toggleFavorite(for id: ConnectionProfile.ID) {
        guard let profile = profile(for: id) else { return }

        var updated = profile
        updated.favorite.toggle()
        save(updated)
        persistConnections()
    }

    func state(for id: ConnectionProfile.ID) -> ConnectionState {
        states[id] ?? .idle
    }

    @discardableResult
    func connect(profile: ConnectionProfile, password: String?) async -> ConnectionState {
        let id = profile.id
        states[id] = .connecting

        do {
            let configuration = try makeConfiguration(for: profile, passwordOverride: password)
            try await connector.testConnection(configuration: configuration)
            let connectedAt = Date()
            states[id] = .connected(connectedAt)
            recordConnection(profile, connectedAt: connectedAt)
            let credential: String?
            if let password {
                credential = password
            } else {
                credential = profile.embeddedPassword
            }
            sessionCredentials[id] = credential
            persistConnections()
        } catch {
            states[id] = .failed(Self.describe(error))
            sessionCredentials[id] = nil
        }

        return states[id] ?? .idle
    }

    func profile(for id: ConnectionProfile.ID) -> ConnectionProfile? {
        saved.first(where: { $0.id == id }) ?? recents.first(where: { $0.id == id })
    }

    // MARK: Helpers

    func disconnect(id: ConnectionProfile.ID) {
        states[id] = .idle
        sessionCredentials[id] = nil
    }

    private func recordConnection(_ profile: ConnectionProfile, connectedAt: Date) {
        var updatedProfile = profile
        updatedProfile.lastConnectedAt = connectedAt

        save(updatedProfile)

        recents.removeAll(where: { $0.id == updatedProfile.id })
        recents.insert(updatedProfile, at: 0)
        recents = Array(recents.prefix(10))
        persistConnections()
    }

    private func sortByFolderThenFavoriteThenName(_ lhs: ConnectionProfile, _ rhs: ConnectionProfile) -> Bool {
        let lhsFolder = lhs.folder?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let rhsFolder = rhs.folder?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

        if lhsFolder != rhsFolder {
            return lhsFolder.localizedCompare(rhsFolder) == .orderedAscending
        }

        if lhs.favorite != rhs.favorite {
            return lhs.favorite && !rhs.favorite
        }

        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }

    private func makeConfiguration(for profile: ConnectionProfile, passwordOverride: String?) throws -> PostgresConnection.Configuration {
        let host = profile.host
        guard !host.isEmpty else {
            throw ConnectionStoreError.invalidHost
        }

        let username = profile.username.isEmpty ? "postgres" : profile.username
        let database = profile.resolvedDatabase
        let password = passwordOverride ?? profile.embeddedPassword

        let tls = try makeTLSConfiguration(for: profile.sslMode)

        var configuration = PostgresConnection.Configuration(
            host: host,
            port: profile.port,
            username: username,
            password: password,
            database: database,
            tls: tls
        )

        if !profile.connectionOptions.isEmpty {
            configuration.options.additionalStartupParameters = profile.connectionOptions
                .sorted(by: { $0.key < $1.key })
                .map { ($0.key, $0.value) }
        }

        return configuration
    }

    private func makeTLSConfiguration(for mode: ConnectionProfile.SSLMode) throws -> PostgresConnection.Configuration.TLS {
        switch mode {
        case .disable:
            return .disable
        case .prefer:
            if let context = try? NIOSSLContext(configuration: .makeClientConfiguration()) {
                return .prefer(context)
            } else {
                return .disable
            }
        case .require:
            do {
                let context = try NIOSSLContext(configuration: .makeClientConfiguration())
                return .require(context)
            } catch {
                throw ConnectionStoreError.tlsUnavailable
            }
        }
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? LocalizedError, let description = error.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}

extension ConnectionStore {
    static func demo() -> ConnectionStore {
        ConnectionStore(persistence: nil)
    }

    func configurationForWorkspace(id: ConnectionProfile.ID) throws -> PostgresConnection.Configuration {
        guard let profile = profile(for: id) else {
            throw ConnectionStoreError.missingProfile
        }
        let password = sessionCredentials[id] ?? profile.embeddedPassword
        return try makeConfiguration(for: profile, passwordOverride: password)
    }
}

enum ConnectionStoreError: LocalizedError {
    case invalidHost
    case tlsUnavailable
    case missingProfile

    var errorDescription: String? {
        switch self {
        case .invalidHost:
            return "The connection is missing a hostname."
        case .tlsUnavailable:
            return "TLS support is unavailable on this system."
        case .missingProfile:
            return "The connection profile could not be found."
        }
    }
}

private extension ConnectionStore {
    func persistConnections() {
        persistence?.updateConnections(saved: saved, recents: recents)
    }
}
