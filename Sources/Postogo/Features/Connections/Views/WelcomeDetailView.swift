import SwiftUI

struct WelcomeDetail: View {
    var onCreateConnection: (() -> Void)?

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)

            VStack(spacing: 20) {
                Image(systemName: "server.rack")
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(.tint)

                Text("Welcome to Postogo")
                    .font(.title)
                    .fontWeight(.semibold)

                Text("Enter a connection string or manual server details to begin exploring schemas, tables, and queries.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 320)

                if let onCreateConnection {
                    Button {
                        onCreateConnection()
                    } label: {
                        Label("New Connection", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
        }
        .ignoresSafeArea()
    }
}
