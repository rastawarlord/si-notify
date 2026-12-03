import SwiftUI

// Light or dark. Dark unless the user picks something else.
enum Appearance: String, CaseIterable, Identifiable {
    case dark, light, system

    static let key = "appearance"
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

struct SettingsView: View {
    let settings: Settings
    var onSignOut: () -> Void

    @AppStorage(OfflineAfter.key) private var offlineAfter = OfflineAfter.standard
    @State private var alertStatus = ""

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    DisplaySettingsView()
                } label: {
                    Label("Display & Accessibility", systemImage: "textformat.size")
                }
            }
            Section {
                Picker("Show offline after", selection: $offlineAfter) {
                    ForEach(OfflineAfter.choices, id: \.0) { Text($0.1).tag($0.0) }
                }
            } header: {
                Text("Connections")
            } footer: {
                Text("A bubble fades when its tool hasn't reported for this long.")
            }
            Section {
                Button("Send test alert") {
                    Task {
                        guard await Alerts.requestPermission() else {
                            alertStatus = "Notifications are off. Turn them on in the Settings app."
                            return
                        }
                        await Alerts.sendTest(title: "Test alert", body: "SI Push test", id: UUID().uuidString)
                        alertStatus = "Test alert sent. It appears in a few seconds."
                    }
                }
            } header: {
                Text("Alerts")
            } footer: {
                Text(alertStatus)
            }
            Section("Server") {
                LabeledContent("Address", value: settings.isDemo ? "Demo mode" : (settings.serverURL.host ?? ""))
                Button(settings.isDemo ? "Exit demo" : "Forget server and code", role: .destructive, action: onSignOut)
            }
        }
        .navigationTitle("Settings")
    }
}
