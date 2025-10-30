import SwiftUI

struct ConnectionEditorView: View {
    enum Mode {
        case create
        case edit

        var title: String {
            switch self {
            case .create:
                return "New Connection"
            case .edit:
                return "Edit Connection"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss

    let mode: Mode
    let original: ConnectionProfile
    let onSave: (ConnectionProfile) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var connectionString: String
    @State private var host: String
    @State private var port: String
    @State private var database: String
    @State private var username: String
    @State private var folder: String
    @State private var embeddedPassword: String
    @State private var sslMode: ConnectionProfile.SSLMode
    @State private var useSSHTunnel: Bool
    @State private var tagsText: String
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case connectionString
        case host
        case database
        case username
        case password
    }

    init(
        mode: Mode,
        profile: ConnectionProfile,
        onSave: @escaping (ConnectionProfile) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.mode = mode
        self.original = profile
        self.onSave = onSave
        self.onCancel = onCancel

        _name = State(initialValue: profile.name)
        _connectionString = State(initialValue: profile.connectionString ?? "")
        _host = State(initialValue: profile.host)
        _port = State(initialValue: String(profile.port))
        _database = State(initialValue: profile.database)
        _username = State(initialValue: profile.username)
        _folder = State(initialValue: profile.folder ?? "")
        _embeddedPassword = State(initialValue: profile.embeddedPassword ?? "")
        _sslMode = State(initialValue: profile.sslMode)
        _useSSHTunnel = State(initialValue: profile.useSSHTunnel)
        _tagsText = State(initialValue: profile.tags.sorted().joined(separator: ", "))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(mode.title)
                .font(.title2)
                .fontWeight(.semibold)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    labeledTextField(
                        "Display Name",
                        placeholder: "Analytics Warehouse",
                        text: $name,
                        focus: .name
                    )

                    labeledTextField(
                        "Folder (optional)",
                        placeholder: "Team / Project",
                        text: $folder,
                        focus: nil
                    )

                    connectionStringSection
                    manualCredentialsSection

                    preferencesSection
                    tagsSection
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: handleCancel)
                Button("Save", action: handleSave)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                Spacer()
            }
        }
        .padding(24)
        .frame(minWidth: 640, maxWidth: 720)
        .frame(minHeight: 520)
    }

    private var isUsingConnectionString: Bool {
        !connectionString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var manualCredentialsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Server & Credentials")
                .font(.headline)
            if isUsingConnectionString {
                Text("Fields below are ignored when a connection string is provided.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                labeledTextField(
                    "Host",
                    placeholder: "db.example.com",
                    text: $host,
                    focus: .host
                )

                HStack(spacing: 16) {
                    labeledTextField(
                        "Port",
                        placeholder: "5432",
                        text: $port,
                        focus: nil
                    )
                    .frame(maxWidth: 140)

                    labeledTextField(
                        "Database",
                        placeholder: "postgres",
                        text: $database,
                        focus: .database
                    )
                }

                HStack(spacing: 16) {
                    labeledTextField(
                        "Username",
                        placeholder: "postgres",
                        text: $username,
                        focus: .username
                    )

                    labeledSecureField(
                        "Stored Password (optional)",
                        placeholder: "••••••",
                        text: $embeddedPassword,
                        focus: .password
                    )
                }
            }

            Text("Leave the password blank to be prompted when connecting.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var connectionStringSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connection String (optional)")
                .font(.headline)

            labeledTextEditor(
                "Database URL",
                placeholder: "postgres://user:password@host:5432/database?sslmode=require",
                text: $connectionString
            )
            .frame(minHeight: 120)

            labeledSecureField(
                "Stored Password (optional)",
                placeholder: "••••••",
                text: $embeddedPassword,
                focus: .password
            )

            Text("Include credentials or leave the password out to be prompted when connecting.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Preferences")
                .font(.headline)

            if !isUsingConnectionString {
                VStack(alignment: .leading, spacing: 8) {
                    Text("SSL Mode")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Picker("", selection: $sslMode) {
                        Text("Disabled").tag(ConnectionProfile.SSLMode.disable)
                        Text("Prefer TLS").tag(ConnectionProfile.SSLMode.prefer)
                        Text("Require TLS").tag(ConnectionProfile.SSLMode.require)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 360)
                }
            } else {
                Text("SSL mode is determined by the connection string (use ?sslmode=prefer | require).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Toggle("Use SSH Tunnel", isOn: $useSSHTunnel)
        }
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tags")
                .font(.headline)

            labeledTextField(
                "Comma-separated tags",
                placeholder: "team:analytics, production",
                text: $tagsText,
                focus: nil
            )

            Text("Tags help filter connections quickly. Separate values with commas.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func labeledTextField(
        _ title: String,
        placeholder: String,
        text: Binding<String>,
        focus: Field?
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let focus {
                TextField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: focus)
            } else {
                TextField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func labeledSecureField(
        _ title: String,
        placeholder: String,
        text: Binding<String>,
        focus: Field?
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let focus {
                SecureField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: focus)
            } else {
                SecureField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labeledTextEditor(
        _ title: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            ZStack(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .padding(8)
                        .font(.system(.body, design: .monospaced))
                }
                TextEditor(text: text)
                    .font(.system(.body, design: .monospaced))
                    .padding(4)
                    .focused($focusedField, equals: .connectionString)
            }
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func handleSave() {
        do {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                throw ValidationError.emptyName
            }
            let trimmedFolder = folder.trimmingCharacters(in: .whitespacesAndNewlines)

            let tags = parseTags(from: tagsText)

            let trimmedConnectionString = connectionString.trimmingCharacters(in: .whitespacesAndNewlines)
            let updatedProfile: ConnectionProfile
            if !trimmedConnectionString.isEmpty {
                do {
                    var parsed = try ConnectionProfile(
                        id: original.id,
                        name: trimmedName,
                        connectionString: trimmedConnectionString,
                        useSSHTunnel: useSSHTunnel,
                        favorite: original.favorite,
                        lastConnectedAt: original.lastConnectedAt,
                        tags: tags,
                        authentication: original.authentication,
                        folder: trimmedFolder.isEmpty ? nil : trimmedFolder
                    )
                    if parsed.embeddedPassword == nil, !embeddedPassword.isEmpty {
                        parsed.embeddedPassword = embeddedPassword
                    }
                    updatedProfile = parsed
                } catch {
                    throw ValidationError.parsing(error.localizedDescription)
                }
            } else {
                let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedHost.isEmpty else {
                    throw ValidationError.emptyHost
                }

                let sanitizedPort = port.trimmingCharacters(in: .whitespacesAndNewlines)
                let portValue: Int
                if sanitizedPort.isEmpty {
                    portValue = 5432
                } else if let parsedPort = Int(sanitizedPort), (1...65535).contains(parsedPort) {
                    portValue = parsedPort
                } else {
                    throw ValidationError.invalidPort
                }

                let trimmedDatabase = database.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedPassword = embeddedPassword.trimmingCharacters(in: .whitespacesAndNewlines)

                updatedProfile = ConnectionProfile(
                    id: original.id,
                    name: trimmedName,
                    host: trimmedHost,
                    port: portValue,
                    database: trimmedDatabase.isEmpty ? "postgres" : trimmedDatabase,
                    username: trimmedUsername.isEmpty ? "postgres" : trimmedUsername,
                    useSSHTunnel: useSSHTunnel,
                    favorite: original.favorite,
                    lastConnectedAt: original.lastConnectedAt,
                    tags: tags,
                    authentication: original.authentication,
                    connectionString: nil,
                    folder: trimmedFolder.isEmpty ? nil : trimmedFolder,
                    embeddedPassword: trimmedPassword.isEmpty ? nil : trimmedPassword,
                    sslMode: sslMode,
                    connectionOptions: original.connectionOptions
                )
            }

            onSave(updatedProfile)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleCancel() {
        onCancel()
        dismiss()
    }

    private func parseTags(from text: String) -> Set<String> {
        let components = text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Set(components)
    }

    private enum ValidationError: LocalizedError {
        case emptyName
        case emptyConnectionString
        case parsing(String)
        case emptyHost
        case invalidPort

        var errorDescription: String? {
            switch self {
            case .emptyName:
                return "Give this connection a display name."
            case .emptyConnectionString:
                return "Enter a valid connection string."
            case let .parsing(message):
                return "Unable to parse connection string: \(message)"
            case .emptyHost:
                return "Enter the hostname or IP address of your server."
            case .invalidPort:
                return "Port must be a number between 1 and 65535."
            }
        }
    }
}
