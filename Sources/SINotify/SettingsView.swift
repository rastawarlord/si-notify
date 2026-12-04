import SwiftUI

// The Settings tab and the About page. Display choices have their own file (Accessibility.swift), as do
// mute and quiet hours (NotificationSettingsView.swift) and feedback (Feedback.swift).

// Light or dark. Dark unless the user picks something else.
enum Appearance: String, CaseIterable, Identifiable {
    case dark, light, system

    static let key = "appearance"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .dark: String(localized: "Dark")
        case .light: String(localized: "Light")
        case .system: String(localized: "System")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

struct SettingsView: View {
    let model: AppModel
    var onChange: (Settings) -> Void
    var onSignOut: () -> Void

    private var settings: Settings { model.settings }
    @State private var confirmingNewAddress = false
    @State private var unsecureURL: URL?  // An http address waiting for "Connect anyway".
    @State private var editingAddress = false
    @State private var newAddress = ""
    @State private var addressRefused = false

    @AppStorage(OfflineAfter.key) private var offlineAfter = OfflineAfter.standard
    @State private var alertStatus = ""
    @State private var alertsDenied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            ScreenTitle("Settings")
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
                            alertStatus = String(localized: "Notifications are off for SI Notify.")
                            alertsDenied = true
                            return
                        }
                        alertsDenied = false
                        await Alerts.sendTest(title: String(localized: "Test alert"), body: String(localized: "SI Notify test"), id: UUID().uuidString)
                        alertStatus = String(localized: "Test alert sent. It appears in a few seconds.")
                    }
                }
                if alertsDenied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button("Open notification settings") { openURL(url) }
                }
            } header: {
                Text("Alerts")
            } footer: {
                Text(alertStatus.isEmpty ? String(localized: "The first time, iOS asks you to allow notifications.") : alertStatus)
            }
            // Only for servers that can mute.
            if model.muting != nil {
                Section {
                    NavigationLink {
                        NotificationSettingsView(model: model)
                    } label: {
                        Label("Mute & quiet hours", systemImage: "bell.slash")
                    }
                }
            }
            FeedbackSection()
            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Label("About", systemImage: "info.circle")
                }
            }
            Section {
                SchemePicker(scheme: Binding(
                    get: { settings.serverURL.scheme?.lowercased() ?? "https" },
                    set: { use(withScheme($0, settings.serverURL)) }
                ))
                LabeledContent("Address", value: settings.serverURL.absoluteString)
                Button("Change address") {
                    newAddress = settings.serverURL.absoluteString
                    editingAddress = true
                }
                SecurityNotice(url: settings.serverURL)
                Button("Forget server and code", role: .destructive, action: onSignOut)
            } header: {
                Text("Server")
            }
            if model.finder != nil || model.server?.finder.available == true {
                finderSection
            }
        }
        .centeredTitleScreen("Settings")
        .alert("Replace address?", isPresented: $confirmingNewAddress) {
            Button("Replace") { Task { await model.requestNewAddress() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The server restarts its tunnel. This app follows. Anything else using the old address needs the new one.")
        }
        .alert("Server address", isPresented: $editingAddress) {
            TextField("Server address", text: $newAddress)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Save") {
                if let url = serverAddress(newAddress) {
                    // Let this alert close before a second one can open.
                    Task { use(url) }
                } else {
                    Task { addressRefused = true }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your pairing code is kept and sent to this address.")
        }
        // An alert, so it is seen: text under the Server section would be below the screen.
        .alert("Address not changed", isPresented: $addressRefused) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enter a server address that uses http or https.")
        }
        .alert("Unsecure connection", isPresented: Binding(
            get: { unsecureURL != nil },
            set: { if !$0 { unsecureURL = nil } }
        ), presenting: unsecureURL) { url in
            Button("Connect anyway", role: .destructive) { save(url) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(UnsecureWarning.message)
        }
    }

    private var finderSection: some View {
        Section {
            Toggle("Follow address changes", isOn: Binding(
                get: { model.server?.finder.enabled ?? (model.finder != nil) },
                set: { on in Task { await model.setFinder(on) } }
            ))
            if model.finder != nil {
                Button("Search now") { Task { await model.findServer(forced: true) } }
                if model.server?.tunnel.mode == "quick" {
                    Button("Replace address") { confirmingNewAddress = true }
                }
            }
            if !model.notice.isEmpty {
                Text(model.notice).font(.footnote).detailText()
            }
        } header: {
            Text("Address finder")
        } footer: {
            Text("Your server posts its address, encrypted, to a public message service (ntfy.sh unless the server is set otherwise). Only your server and this app can read it.")
        }
    }

    // A new address or scheme. http asks first.
    private func use(_ url: URL) {
        guard url != settings.serverURL else { return }
        if isUnsecure(url) { unsecureURL = url } else { save(url) }
    }

    private func save(_ url: URL) {
        onChange(Settings(serverURL: url, pairCode: settings.pairCode))
    }
}

// What the app is and what it does with your information.
struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? String(localized: "Unknown")
    }

    var body: some View {
        List {
            ScreenTitle("About")
            Section {
                Text("SI Notify, short for Super Intelligence Notifications, shows notifications and status from your AI assistants, agents and scripts.")
                LabeledContent("Version", value: version)
            }
            Section("Status colors") {
                Text("Green: OK or working. Yellow: waiting for you. Red: error. A faded bubble means it hasn't been heard from.")
            }
            Section {
                Text("1. On the computer that runs your SI Notify server, start it:")
                command("npm start")
                Text("2. Give it a secure address with a tunnel:")
                command("cloudflared tunnel --url http://127.0.0.1:8787")
                Text("3. Enter the https address it prints, and your pairing code, in this app. Tap Connect.")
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
                Text("Use an unsecured connection only on a network you trust. Never use it on public or shared Wi-Fi. To switch between https and http, or to change the address, use Server in Settings.")
            }
            Section("Start with your computer") {
                Text("So the server and its tunnel come back after a restart, run this once in the server folder:")
                command("npm run service:install")
                Text("Then turn on Follow address changes in Settings, so this app can find the new tunnel address.")
            }
            Section("Wrong pairing codes") {
                Text("After 5 wrong tries from one address, your server blocks that address for 5 hours. To lift the block sooner, run this in the server folder:")
                command("npm run unlock")
            }
            Section("Connect your AI tools") {
                Text("Tools report to your SI Notify server. It includes a sender for AI assistants, agents and scripts on Mac, Windows and Linux. In the server folder, this prints the setup for apps that accept MCP servers:")
                command("python3 sender/si_notify.py snippet mcp")
                Text("The server's README lists the other tools and how to send with a web request.")
            }
            Section("Pins, archive and mute") {
                Text("Pinned messages stay at the top and Clear all leaves them. Archived messages are kept on your server until you delete them. Muted senders and quiet hours stop notifications; the messages still arrive, and during quiet hours errors still notify.")
            }
            Section("Deleted messages") {
                Text("Cleared and deleted messages go to Trash on your server for \(ServerMessage.keepDays) days. There you can restore them, or delete them forever.")
            }
            Section("Links") {
                Text("Links in messages open when you tap them, from any sender and with any protocol. SI Notify does not check them.")
            }
            PermissionsSection()
            Section("Your information") {
                Text("The app connects to the server address you enter. Your pairing code is kept in this device's Keychain. There are no ads.")
            }
        }
        .centeredTitleScreen("About")
    }

    private func command(_ text: String) -> some View {
        Text(text).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
    }
}
