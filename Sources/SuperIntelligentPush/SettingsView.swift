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
    var onChange: (Settings) -> Void
    var onSignOut: () -> Void

    @State private var confirmUnsecure = false

    @AppStorage(OfflineAfter.key) private var offlineAfter = OfflineAfter.standard
    @State private var alertStatus = ""
    @State private var alertsDenied = false
    @Environment(\.openURL) private var openURL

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
                            alertStatus = "Notifications are off for SI Push."
                            alertsDenied = true
                            return
                        }
                        alertsDenied = false
                        await Alerts.sendTest(title: "Test alert", body: "SI Push test", id: UUID().uuidString)
                        alertStatus = "Test alert sent. It appears in a few seconds."
                    }
                }
                if alertsDenied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button("Open notification settings") { openURL(url) }
                }
            } header: {
                Text("Alerts")
            } footer: {
                Text(alertStatus.isEmpty ? "The first time, iOS asks you to allow notifications." : alertStatus)
            }
            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Label("About", systemImage: "info.circle")
                }
            }
            Section("Server") {
                SchemePicker(scheme: Binding(
                    get: { settings.serverURL.scheme?.lowercased() ?? "https" },
                    set: { chosen in
                        if chosen == "http" { confirmUnsecure = true } else { use(chosen) }
                    }
                ))
                LabeledContent("Address", value: settings.serverURL.absoluteString)
                SecurityNotice(url: settings.serverURL)
                Button("Forget server and code", role: .destructive, action: onSignOut)
            }
        }
        .navigationTitle("Settings")
        .alert("Unsecure connection", isPresented: $confirmUnsecure) {
            Button("Connect anyway", role: .destructive) { use("http") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(UnsecureWarning.message)
        }
    }

    // Switches between https and http, keeping the address and pairing code.
    private func use(_ scheme: String) {
        onChange(Settings(serverURL: withScheme(scheme, settings.serverURL), pairCode: settings.pairCode))
    }
}

// What the app is and what it does with your information.
struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
    }

    var body: some View {
        List {
            Section {
                Text("SI Push shows notifications and status from your AI assistants, agents and scripts.")
                LabeledContent("Version", value: version)
            }
            Section("Status colors") {
                Text("Green: OK or working. Yellow: waiting for you. Red: error. A faded bubble means it hasn't been heard from.")
            }
            Section {
                Text("1. On the computer that runs your push server, start it:")
                command("npm start")
                Text("2. Give it a secure address with a tunnel:")
                command("cloudflared tunnel --url http://127.0.0.1:8787")
                Text("3. Enter the https address it prints, and your pairing code, in this app.")
            } header: {
                Label("Secure connection (recommended)", systemImage: "lock.fill")
            } footer: {
                Text("The address of a quick tunnel changes each time the tunnel restarts.")
            }
            Section {
                Text("1. Start the server with home network access:")
                command("npm run start:lan")
                Text("2. Choose Unsecured (http), then enter the address the server prints, for example 192.168.1.20:8787, and your pairing code.")
                Text("3. Choose Connect anyway.")
            } header: {
                Label("Unsecured connection", systemImage: "lock.open.fill")
            }
            Section("The risk") {
                UnsecureWarning()
                Text("Use an unsecured connection only on a network you trust. Never use it on public or shared Wi-Fi. To switch between https and http, use Connection under Server in Settings.")
            }
            Section("Links") {
                Text("Links in messages open when you tap them, from any sender and with any protocol. SI Push does not check them.")
            }
            PermissionsSection()
            Section("Your information") {
                Text("The app connects to the server address you enter. Your pairing code is kept in this device's Keychain. There are no ads.")
            }
        }
        .navigationTitle("About")
    }

    private func command(_ text: String) -> some View {
        Text(text).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
    }
}
