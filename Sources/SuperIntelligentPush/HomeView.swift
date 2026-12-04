import SwiftUI

// Home tab: unread count, connection bubbles and server status.
struct HomeView: View {
    let model: AppModel
    var onShowMessages: () -> Void
    @AppStorage(OfflineAfter.key) private var offlineAfter = OfflineAfter.standard
    @AppStorage(Pref.reduceMotion) private var reduceMotion = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countSize = 56.0
    @ScaledMetric(relativeTo: .caption) private var bubbleWidth = 90.0

    var body: some View {
        List {
            // The title is in the list so it can be centered and grow with large text sizes.
            Text("SI Notifications")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .accessibilityAddTraits(.isHeader)

            Section {
                // The whole box opens Messages.
                Button(action: onShowMessages) {
                    VStack(spacing: 4) {
                        Text("\(model.unacked)")
                            .font(.system(size: countSize, weight: .bold))
                            .foregroundStyle(model.unacked > 0 ? Color.orange : Color.secondary)
                            .minimumScaleFactor(0.5)
                        Text("unread").font(.title3).detailText()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens Messages")
            }
            Section("Connections") {
                if model.connections.isEmpty {
                    Text("A bubble appears here when a tool first sends with its name.")
                        .detailText()
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: min(bubbleWidth, 150)), alignment: .top)], spacing: 16) {
                        ForEach(model.connections) { connection in
                            ConnectionBubble(connection: connection, offlineAfterMinutes: offlineAfter)
                                .transition(reduceMotion || systemReduceMotion ? .identity : .scale.combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, 8)
                    .animation(reduceMotion || systemReduceMotion ? nil : .spring(duration: 0.5, bounce: 0.4), value: model.connections.map(\.name))
                }
            }
            Section("Server status") {
                SecurityNotice(url: model.settings.serverURL, brief: true)
                Label {
                    Text(statusText)
                } icon: {
                    Image(systemName: "circle.fill").font(.caption).foregroundStyle(statusColor)
                }
                if model.isBlocked {
                    Text("Automatic checks are paused until then. To lift the block sooner, run npm run unlock in the server folder.")
                        .font(.footnote)
                        .detailText()
                } else if model.isPaused {
                    Text("Automatic checks are paused. Pull down to try once more, or choose Forget server and code in Settings to enter the code again.")
                        .font(.footnote)
                        .detailText()
                } else if !model.error.isEmpty && !isUnsecure(model.settings.serverURL) {
                    Text("Under Server in Settings, enter your server's https address, or choose Unsecured if it only uses http.")
                        .font(.footnote)
                        .detailText()
                }
                if !model.notice.isEmpty {
                    Text(model.notice).font(.footnote).detailText()
                }
                // Only while the server answers: older news could mislead.
                if model.error.isEmpty, let server = model.server {
                    LabeledContent("Computer", value: server.keepsAwake ? "\(server.name) · staying awake" : server.name)
                    if server.tunnel.mode != "none" {
                        LabeledContent("Tunnel") {
                            Text(server.tunnelText).foregroundStyle(server.tunnel.state == "up" ? Color.secondary : Color.orange)
                        }
                    }
                }
                if let updated = model.lastUpdated {
                    LabeledContent(model.error.isEmpty ? "Last checked" : "Last reached",
                                   value: updated.formatted(date: .omitted, time: .shortened))
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // The bar here is empty, so iOS draws nothing behind it. This fills it, and the status bar,
        // so scrolled content doesn't run under the clock.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(Color(uiColor: .systemGroupedBackground))
        }
        .refreshable { await model.refresh() }
    }

    private var statusText: String {
        if !model.error.isEmpty { return model.error }
        return model.lastUpdated == nil ? "Connecting…" : "Connected"
    }

    private var statusColor: Color {
        if !model.error.isEmpty { return .red }
        return model.lastUpdated == nil ? .gray : .green
    }
}
