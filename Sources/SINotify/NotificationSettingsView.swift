import SwiftUI

// Settings > Mute & quiet hours.
//
// These live on the server, because the server is what sends notifications. A silenced message still
// arrives in the list and counts as unread; it just doesn't notify. Errors still notify during quiet
// hours, but never from a muted sender.
struct NotificationSettingsView: View {
    let model: AppModel
    @State private var on = false
    @State private var start = QuietHours.date(from: "22:00")
    @State private var end = QuietHours.date(from: "07:00")

    var body: some View {
        Form {
            ScreenTitle("Mute & Quiet")
            if !model.listNotice.isEmpty {
                Text(model.listNotice).foregroundStyle(.orange)
            }
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            }
            Section {
                Toggle("Quiet hours", isOn: $on)
                if on {
                    DatePicker("From", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: $end, displayedComponents: .hourAndMinute)
                }
                // Nothing is sent until Save, so half-chosen times never take effect.
                Button("Save quiet hours") {
                    Task {
                        await model.setQuiet(on: on, start: QuietHours.clock(from: start), end: QuietHours.clock(from: end))
                    }
                }
                .disabled(!changed)
            } footer: {
                Text("During quiet hours only errors notify. Times follow this device's time zone.")
            }
            Section {
                if model.knownSenders.isEmpty {
                    Text("Senders appear here once they have reported in.").detailText()
                }
                ForEach(model.knownSenders, id: \.self) { sender in
                    Toggle(sender, isOn: Binding(
                        get: { model.isMuted(sender) },
                        set: { muted in Task { await model.setMuted(sender, muted) } }
                    ))
                }
            } header: {
                Text("Muted senders")
            } footer: {
                Text("A muted sender's messages arrive without a notification. This works for notifications your server sends, which today means the web app on your Home Screen.")
            }
        }
        .centeredTitleScreen("Mute & Quiet")
        .onAppear(perform: showSaved)
        .onDisappear { model.clearNotices() }
    }

    // True when what is on screen differs from what the server holds.
    private var changed: Bool {
        guard let quiet = model.muting?.quiet else { return false }
        return on != quiet.on || (on && (QuietHours.clock(from: start) != quiet.start || QuietHours.clock(from: end) != quiet.end))
    }

    private func showSaved() {
        guard let quiet = model.muting?.quiet else { return }
        on = quiet.on
        start = QuietHours.date(from: quiet.start)
        end = QuietHours.date(from: quiet.end)
    }
}
