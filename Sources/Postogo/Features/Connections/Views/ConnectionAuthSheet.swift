import SwiftUI

struct ConnectionAuthSheet: View {
    let profile: ConnectionProfile
    let onSubmit: @MainActor (_ password: String) async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var password: String = ""
    @State private var isSubmitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect to \(profile.name)")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Enter the database password for \(profile.username) @ \(profile.host). Leave blank if the server allows trust authentication.")
                .font(.callout)
                .foregroundStyle(.secondary)

            SecureField("Password", text: $password)
                .textFieldStyle(.roundedBorder)
                .disabled(isSubmitting)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    Task {
                        guard !isSubmitting else { return }
                        isSubmitting = true
                        await onSubmit(password)
                        isSubmitting = false
                        dismiss()
                    }
                } label: {
                    if isSubmitting {
                        ProgressView()
                            .progressViewStyle(.circular)
                    } else {
                        Text("Connect")
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(isSubmitting)
            }
        }
        .padding(24)
        .frame(minWidth: 420)
    }
}
