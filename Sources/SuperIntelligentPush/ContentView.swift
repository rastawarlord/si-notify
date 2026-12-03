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

// First run: server address and pairing code.
struct SetupView: View {
    var onSave: (Settings) -> Void

    @State private var address = ""
    @State private var code = ""
    @State private var error = ""

    var body: some View {
        Form {
            // The title is in the list so it can grow with large text sizes.
            Text("SI Push")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .listRowBackground(Color.clear)

            Section {
                TextField("https://your-server.example.com", text: $address)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Pairing code", text: $code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Server")
            } footer: {
                Text("Enter the address of your push server and its pairing code.")
            }

            Button("Save") {
                guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)),
                      url.scheme == "https", url.host != nil else {
                    error = "Enter a full https:// address."
                    return
                }
                let trimmed = code.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else {
                    error = "Enter the pairing code."
                    return
                }
                error = ""
                onSave(Settings(serverURL: url, pairCode: trimmed))
            }

            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
            }

            Section {
                Button("Try the demo") {
                    Task {
                        await DemoStore.shared.reset()
                        onSave(.demo)
                    }
                }
            } footer: {
                Text("Shows sample messages. No server needed.")
            }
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
                    Text(message.body).font(.body).textSelection(.enabled)
                    Text([message.source, message.displayDate].compactMap { $0 }.joined(separator: " · ")).font(.caption).detailText()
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
