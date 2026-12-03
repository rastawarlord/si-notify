import SwiftUI

struct ContentView: View {
    @State private var settings: Settings? = Settings.load()

    var body: some View {
        Group {
            if let settings {
                MainTabs(settings: settings) {
                    Settings.clear()
                    self.settings = nil
                }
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
    var onSignOut: () -> Void
    @State private var model: AppModel

    init(settings: Settings, onSignOut: @escaping () -> Void) {
        self.onSignOut = onSignOut
        _model = State(initialValue: AppModel(settings: settings))
    }

    var body: some View {
        TabView {
            NavigationStack { HomeView(model: model) }
                .tabItem { Label("Home", systemImage: "house") }
            NavigationStack { MessagesView(model: model) }
                .tabItem { Label("Messages", systemImage: "tray") }
                .badge(model.unacked)
            NavigationStack { SettingsView(settings: model.settings, onSignOut: onSignOut) }
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .task {
            // Poll while the app is open.
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
}

// Shown wherever an http server is in use. Icon and words, so it doesn't rely on color.
struct UnsecureWarning: View {
    static let message = "This connection is not secure and can't be trusted. Others on the network can read or change your pairing code and messages."

    var brief = false  // One line for the Home screen.

    var body: some View {
        Label {
            Text(brief ? "Not secure. This connection can't be trusted." : Self.message)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}

// Every permission SI Push can ask for, and when. Shown before anything is requested.
struct PermissionsSection: View {
    var body: some View {
        Section {
            Label("Notifications: asked only when you tap Send test alert in Settings. Used to show alerts.", systemImage: "bell")
            Label("Local network: asked only if your server is on your home network. Used to reach that server.", systemImage: "network")
        } header: {
            Text("Permissions")
        } footer: {
            Text("SI Push asks for nothing else. You can change these at any time in the Settings app.")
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
    @State private var error = ""
    @State private var unconfirmed: Settings?  // An http server waiting for "Connect anyway".

    var body: some View {
        Form {
            // The title is in the list so it can grow with large text sizes.
            Text("SI Push")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .listRowBackground(Color.clear)

            Section {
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
                Text("Enter the address of your push server and its pairing code. https is used unless you type http://.")
            }

            if let url = serverAddress(address) {
                SecurityNotice(url: url)
            }

            Button("Save") {
                guard let url = serverAddress(address) else {
                    error = "Enter a server address that uses http or https."
                    return
                }
                let trimmed = code.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else {
                    error = "Enter the pairing code."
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

// All messages, newest first.
struct MessagesView: View {
    let model: AppModel

    var body: some View {
        List {
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if model.messages.isEmpty {
                Text("No messages yet.").detailText()
            }
            ForEach(model.messages) { message in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(message.title).font(.headline)
                        Spacer()
                        if !message.acked {
                            Circle().fill(.orange).frame(width: 8, height: 8)
                        }
                    }
                    if !message.body.isEmpty {
                        Text(message.body).font(.body).textSelection(.enabled)
                    }
                    Text([message.source, message.displayDate].compactMap { $0 }.joined(separator: " · ")).font(.caption).detailText()
                    if message.secure == false {
                        Label("Sent without encryption", systemImage: "lock.open.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.vertical, 4)
                .swipeActions(edge: .trailing) {
                    if !message.acked {
                        Button("Acknowledge") { model.acknowledge(ids: [message.id]) }
                            .tint(.green)
                    }
                }
            }
        }
        .navigationTitle("Messages")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Acknowledge all") { model.acknowledge(all: true) }
                    .disabled(model.unacked == 0)
            }
        }
        .refreshable { await model.refresh() }
    }
}
