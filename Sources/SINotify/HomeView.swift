import SwiftUI

// Home tab: the unread count (tap it to open Messages), a bubble for every tool that reports in, and
// the health of the server: connection, computer, tunnel and when it was last checked.
struct HomeView: View {
    let model: AppModel
    var onShowMessages: () -> Void
    @AppStorage(OfflineAfter.key) private var offlineAfter = OfflineAfter.standard
    @AppStorage(Pref.reduceMotion) private var reduceMotion = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countSize = 56.0
    @ScaledMetric(relativeTo: .caption) private var bubbleWidth = 90.0
    @State private var showingChecks = false

    var body: some View {
        List {
            ScreenTitle("SI Notify")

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
                    LabeledContent("Computer", value: server.keepsAwake ? String(localized: "\(server.name) · staying awake") : server.name)
                    if server.tunnel.mode != "none" {
                        MiddleRow(title: "Tunnel") {
                            TunnelImage(state: server.tunnel.state, traffic: server.tunnel.traffic,
                                        still: reduceMotion || systemReduceMotion)
                        } value: {
                            Text(server.tunnelText).foregroundStyle(server.tunnel.state == "up" ? Color.secondary : Color.orange)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if let updated = model.lastUpdated {
                    MiddleRow(title: model.error.isEmpty ? "Last checked" : "Last reached") {
                        Button { showingChecks = true } label: {
                            Image(systemName: "calendar").font(.title3).frame(minWidth: 50, minHeight: 28)
                        }
                        // Only the calendar is the button, not the whole row.
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Check history")
                    } value: {
                        Text(updated.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .centeredTitleScreen("Home")
        .sheet(isPresented: $showingChecks) { CheckHistoryView(log: model.checks) }
        .refreshable { await model.refresh() }
    }

    private var statusText: String {
        if !model.error.isEmpty { return model.error }
        return model.lastUpdated == nil ? String(localized: "Connecting…") : String(localized: "Connected")
    }

    private var statusColor: Color {
        if !model.error.isEmpty { return .red }
        return model.lastUpdated == nil ? .gray : .green
    }
}

// A network tunnel: a pipe with data going both ways. More traffic means more dots, moving faster;
// with none it sits still. Green is up, orange an interruption (starting or being replaced), red down.
struct TunnelImage: View {
    let state: String
    let traffic: Int          // 0 to 3.
    var still = false         // Reduce motion.
    @AppStorage(Pref.colorBlind) private var colorBlind = false
    // Animating costs processor time, so the dots also stop while the device is saving power.
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ScaledMetric(relativeTo: .body) private var scaled = 18.0

    private var color: Color {
        if state == "starting" { return .orange }
        return StatusStyle(status: state == "up" ? "ok" : "error", colorBlind: colorBlind).color
    }

    private var words: String { [String(localized: "no traffic"), String(localized: "light traffic"), String(localized: "busy"), String(localized: "heavy traffic")][min(max(traffic, 0), 3)] }

    var body: some View {
        let height = min(scaled, 28)
        let moving = Self.moves(traffic: traffic, still: still, lowPower: lowPower)
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !moving)) { time in
            Canvas { context, size in
                draw(in: context, size: size, seconds: moving ? time.date.timeIntervalSinceReferenceDate : 0)
            }
        }
        // The system posts this from a background thread.
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .frame(width: height * 2.8, height: height)
        .background(color.opacity(0.15), in: Capsule())
        .overlay(Capsule().stroke(color, lineWidth: 1.5))
        .accessibilityElement()
        .accessibilityLabel(words)
    }

    // The dots move only when there is traffic, motion is welcome and power isn't being saved.
    static func moves(traffic: Int, still: Bool, lowPower: Bool) -> Bool {
        traffic > 0 && !still && !lowPower
    }

    private func draw(in context: GraphicsContext, size: CGSize, seconds: Double) {
        let dot = size.height * 0.2
        let lanes = [(y: size.height * 0.32, direction: 1.0), (y: size.height * 0.68, direction: -1.0)]
        for lane in lanes {
            guard traffic > 0 else {
                // A quiet line: nothing is going through.
                var line = Path()
                line.move(to: CGPoint(x: size.height * 0.4, y: lane.y))
                line.addLine(to: CGPoint(x: size.width - size.height * 0.4, y: lane.y))
                context.stroke(line, with: .color(color.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
                continue
            }
            let crossing = [3.0, 1.8, 1.0][min(traffic, 3) - 1]  // Seconds from end to end.
            let count = traffic + 1
            for index in 0..<count {
                var position = (seconds / crossing + Double(index) / Double(count)).truncatingRemainder(dividingBy: 1)
                if lane.direction < 0 { position = 1 - position }
                let x = size.height * 0.3 + position * (size.width - size.height * 0.6)
                context.fill(Path(ellipseIn: CGRect(x: x - dot / 2, y: lane.y - dot / 2, width: dot, height: dot)),
                             with: .color(color))
            }
        }
    }
}
