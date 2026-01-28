import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {
    init() {
        let view = SettingsView()
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Home Assistant Settings"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        return nil
    }
}

struct SettingsView: View {
    @State private var haURL: String = Defaults.haURL
    @State private var entityId: String = Defaults.entityId
    @State private var token: String = KeychainHelper.loadToken() ?? ""
    @State private var saved = false
    @State private var testStatus: String = ""
    @State private var testing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Home Assistant")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                TextField("HA URL", text: $haURL)
                TextField("Entity ID", text: $entityId)
                SecureField("Long-Lived Access Token", text: $token)
            }

            HStack {
                Button("Save") {
                    Defaults.haURL = haURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    Defaults.entityId = entityId.trimmingCharacters(in: .whitespacesAndNewlines)
                    _ = KeychainHelper.saveToken(token.trimmingCharacters(in: .whitespacesAndNewlines))
                    saved = true
                }
                Button("Test Connection") {
                    testConnection()
                }
                .disabled(testing)
                if saved {
                    Text("Saved")
                        .foregroundStyle(.secondary)
                }
            }
            if !testStatus.isEmpty {
                Text(testStatus)
                    .foregroundStyle(testStatus.hasPrefix("OK") ? .green : .secondary)
            }
            Spacer()
        }
        .padding(16)
        .frame(width: 420, height: 260)
    }

    private func testConnection() {
        let urlString = haURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokenValue = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: urlString + "/api/") else {
            testStatus = "Invalid URL"
            return
        }
        testing = true
        testStatus = "Testing..."
        var request = URLRequest(url: url, timeoutInterval: 3.0)
        if !tokenValue.isEmpty {
            request.setValue("Bearer \(tokenValue)", forHTTPHeaderField: "Authorization")
        }
        URLSession.shared.dataTask(with: request) { _, response, error in
            DispatchQueue.main.async {
                testing = false
                if let error = error {
                    testStatus = "Error: \(error.localizedDescription)"
                    return
                }
                if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                    testStatus = "OK: Connected to Home Assistant"
                } else if let http = response as? HTTPURLResponse {
                    testStatus = "Error: HTTP \(http.statusCode)"
                } else {
                    testStatus = "Error: Unexpected response"
                }
            }
        }.resume()
    }
}
