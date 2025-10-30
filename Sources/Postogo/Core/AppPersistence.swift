import Foundation
import os.log

final class AppPersistence {
    struct State: Codable {
        var savedConnections: [ConnectionProfile] = []
        var recentConnections: [ConnectionProfile] = []
        var openWorkspaceIDs: [ConnectionProfile.ID] = []
        var workspaceQueryText: [ConnectionProfile.ID: String] = [:]
        var workspaceQueryHistory: [ConnectionProfile.ID: [QueryHistoryEntry]] = [:]

        init() { }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            savedConnections = try container.decodeIfPresent([ConnectionProfile].self, forKey: .savedConnections) ?? []
            recentConnections = try container.decodeIfPresent([ConnectionProfile].self, forKey: .recentConnections) ?? []
            openWorkspaceIDs = try container.decodeIfPresent([ConnectionProfile.ID].self, forKey: .openWorkspaceIDs) ?? []
            workspaceQueryText = try container.decodeIfPresent([ConnectionProfile.ID: String].self, forKey: .workspaceQueryText) ?? [:]
            workspaceQueryHistory = try container.decodeIfPresent([ConnectionProfile.ID: [QueryHistoryEntry]].self, forKey: .workspaceQueryHistory) ?? [:]
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(savedConnections, forKey: .savedConnections)
            try container.encode(recentConnections, forKey: .recentConnections)
            try container.encode(openWorkspaceIDs, forKey: .openWorkspaceIDs)
            try container.encode(workspaceQueryText, forKey: .workspaceQueryText)
            try container.encode(workspaceQueryHistory, forKey: .workspaceQueryHistory)
        }

        private enum CodingKeys: String, CodingKey {
            case savedConnections
            case recentConnections
            case openWorkspaceIDs
            case workspaceQueryText
            case workspaceQueryHistory
        }
    }

    private let logger = Logger(subsystem: "app.postogo.persistence", category: "AppPersistence")
    private let stateURL: URL
    private var stateCache: State
    private let queue = DispatchQueue(label: "app.postogo.persistence", qos: .utility)

    init(preview: Bool = false) {
        let baseURL: URL
        if preview {
            baseURL = FileManager.default.temporaryDirectory.appendingPathComponent("PostogoPreview", isDirectory: true)
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            baseURL = appSupport.appendingPathComponent("Postogo", isDirectory: true)
        }

        if !FileManager.default.fileExists(atPath: baseURL.path) {
            do {
                try FileManager.default.createDirectory(at: baseURL, withIntermediateDirectories: true)
            } catch {
                logger.error("Failed to create application support directory: \(error.localizedDescription)")
            }
        }

        self.stateURL = baseURL.appendingPathComponent("state.json")
        if
            let data = try? Data(contentsOf: stateURL),
            let decoded = try? JSONDecoder().decode(State.self, from: data)
        {
            stateCache = decoded
        } else {
            stateCache = State()
        }
    }

    var state: State {
        stateCache
    }

    func updateConnections(saved: [ConnectionProfile], recents: [ConnectionProfile]) {
        stateCache.savedConnections = saved
        stateCache.recentConnections = recents
        persist()
    }

    func updateWorkspaces(
        openWorkspaces: [ConnectionProfile.ID],
        queryTexts: [ConnectionProfile.ID: String],
        queryHistories: [ConnectionProfile.ID: [QueryHistoryEntry]]
    ) {
        stateCache.openWorkspaceIDs = openWorkspaces
        stateCache.workspaceQueryText = queryTexts
        stateCache.workspaceQueryHistory = queryHistories
        persist()
    }

    private func persist() {
        let state = stateCache
        queue.async { [logger, stateURL] in
            do {
                let data = try JSONEncoder().encode(state)
                try data.write(to: stateURL, options: .atomic)
            } catch {
                logger.error("Failed to persist state: \(error.localizedDescription)")
            }
        }
    }
}
