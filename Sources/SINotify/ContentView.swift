import SwiftUI

// The app's frame. With no saved server it shows the setup screen; otherwise the three tabs, which share
// one AppModel. Also here: the https/http choice, the warning shown for every unsecured connection and
// the list of permissions, because setup, Home, Settings and About all use them.
//
// Choosing another server address builds a fresh model (see .id below), so nothing from the old server
// stays on screen. Forgetting the server also removes the check history and the finder's key.

struct ContentView: View {
    @State private var settings: Settings? = Settings.load()

    var body: some View {
        Group {
            if let settings {
                MainTabs(settings: settings, onChange: { newSettings in
                    newSettings.save()
                    self.settings = newSettings
                }, onSignOut: {
                    Settings.clear()
                    CheckLog.standard.clear()
                    self.settings = nil
                })
                .id(settings.serverURL)  // A new address starts fresh.
            } else {
                NavigationStack {
                    SetupView { newSettings in
                        newSettings.save()
                        settings = newSettings
                    }
                }
            }
        }
        .modifier(DisplayPreferences())
    }
}

// Home, Messages and Settings tabs.
struct MainTabs: View {
    var onChange: (Settings) -> Void
    var onSignOut: () -> Void
    @State private var model: AppModel
    @State private var tab = Tab.home

    private enum Tab { case home, messages, settings }

    init(settings: Settings, onChange: @escaping (Settings) -> Void, onSignOut: @escaping () -> Void) {
        self.onChange = onChange
        self.onSignOut = onSignOut
        _model = State(initialValue: AppModel(settings: settings))
    }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView(model: model, onShowMessages: { tab = .messages }) }
                .tabItem { Label("Home", systemImage: "house") }
                .tag(Tab.home)
            NavigationStack { MessagesView(model: model) }
                .tabItem { Label("Messages", systemImage: "tray") }
                .badge(model.unacked)
                .tag(Tab.messages)
            NavigationStack { SettingsView(model: model, onChange: onChange, onSignOut: onSignOut) }
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .task {
            let code = model.settings.pairCode
            model.onMoved = { onChange(Settings(serverURL: $0, pairCode: code)) }
            // Poll while the app is open.
            while !Task.isCancelled {
                await model.poll()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
}

// https or http.
struct SchemePicker: View {
    @Binding var scheme: String

    var body: some View {
        Picker("Connection", selection: $scheme) {
            Text("Secure (https)").tag("https")
            Text("Unsecured (http)").tag("http")
        }
        .pickerStyle(.segmented)
    }
}

// Shown wherever an http server is in use. Icon and words, so it doesn't rely on color.
struct UnsecureWarning: View {
    static var message: String {
        String(localized: "This connection is not secure and can't be trusted. Others on the network can read or change your pairing code and messages.")
    }

    var brief = false  // One line for the Home screen.

    var body: some View {
        Label {
            Text(brief ? String(localized: "Not secure. This connection can't be trusted.") : Self.message)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}

// Every permission SI Notify can ask for, and when. Shown before anything is requested.
struct PermissionsSection: View {
    var body: some View {
        Section {
            Label("Notifications: asked only when you tap Send test alert in Settings. Used to show alerts.", systemImage: "bell")
            Label("Local network: asked only if your server is on your home network. Used to reach that server.", systemImage: "network")
        } header: {
            Text("Permissions")
        } footer: {
            Text("SI Notify asks for nothing else. You can change these at any time in the Settings app.")
        }
    }
}

// Says which kind of connection an address gives.
struct SecurityNotice: View {
    let url: URL
    var brief = false

    var body: some View {
        if isUnsecure(url) {
            UnsecureWarning(brief: brief)
        } else {
            Label {
                Text("Secure connection (https)")
            } icon: {
                Image(systemName: "lock.fill").foregroundStyle(.green)
            }
        }
    }
}

// First run: server address and pairing code.
struct SetupView: View {
    var onSave: (Settings) -> Void

    @State private var address = ""
    @State private var code = ""
    @State private var scheme = "https"
    @State private var error = ""
    @State private var unconfirmed: Settings?  // An http server waiting for "Connect anyway".

    var body: some View {
        Form {
            ScreenTitle("SI Notify")

            Section {
                SchemePicker(scheme: $scheme)
                TextField("Server address", text: $address)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Pairing code", text: $code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Server")
            } footer: {
                Text("Choose https or http, then enter your SI Notify server's address and pairing code.")
            }

            if let url = serverAddress(address, defaultScheme: scheme) {
                SecurityNotice(url: url)
            }

            Button("Connect") {
                guard let url = serverAddress(address, defaultScheme: scheme) else {
                    error = String(localized: "Enter a server address that uses http or https.")
                    return
                }
                let trimmed = code.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else {
                    error = String(localized: "Enter the pairing code.")
                    return
                }
                error = ""
                let settings = Settings(serverURL: url, pairCode: trimmed)
                if isUnsecure(url) {
                    unconfirmed = settings
                } else {
                    onSave(settings)
                }
            }

            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
            }

            PermissionsSection()
        }
        // A typed http:// or https:// moves the picker to match.
        .onChange(of: address) {
            if let typed = ["http", "https"].first(where: { address.lowercased().hasPrefix($0 + "://") }) {
                scheme = typed
            }
        }
        // And the picker rewrites a typed one.
        .onChange(of: scheme) {
            if address.contains("://"), let url = serverAddress(address), url.scheme?.lowercased() != scheme {
                address = withScheme(scheme, url).absoluteString
            }
        }
        .alert("Unsecure connection", isPresented: Binding(
            get: { unconfirmed != nil },
            set: { if !$0 { unconfirmed = nil } }
        ), presenting: unconfirmed) { settings in
            Button("Connect anyway", role: .destructive) { onSave(settings) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(UnsecureWarning.message)
        }
    }
}
