import SwiftUI

// The bubbles on Home: one for each tool that reports in with a name. The server records the name, the
// last status and when it was heard from; the app decides when that is old enough to call it offline.
// Names come from the sender, in any language, and are shown as sent.

// How long a sender can be quiet before its bubble shows as offline.
enum OfflineAfter {
    static let key = "offlineAfterMinutes"
    static let standard = 30
    static var choices: [(Int, String)] { [(15, String(localized: "15 min")), (30, String(localized: "30 min")), (60, String(localized: "1 hour")), (240, String(localized: "4 hours"))] }
}

// Round icon with the sender's initials, a status dot and the status in words.
struct ConnectionBubble: View {
    let connection: Connection
    let offlineAfterMinutes: Int

    @AppStorage(Pref.statusSymbols) private var statusSymbols = true
    @AppStorage(Pref.colorBlind) private var colorBlind = false
    @AppStorage(Pref.highContrast) private var highContrast = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isOffline: Bool {
        guard let seen = connection.lastSeenDate else { return true }
        return Date().timeIntervalSince(seen) > TimeInterval(offlineAfterMinutes * 60)
    }

    private var state: StatusStyle { StatusStyle(status: connection.status, colorBlind: colorBlind) }

    private var initials: String {
        let words = connection.name.split(whereSeparator: { " -_".contains($0) })
        let letters = words.count > 1 ? words.prefix(2).compactMap(\.first).map(String.init).joined() : String(connection.name.prefix(2))
        return letters.uppercased()
    }

    // The same name always gets the same color. Green, yellow and red are left for status.
    private var tint: Color {
        let colors: [Color] = [.blue, .purple, .indigo, .teal, .pink, .brown]
        let sum = connection.name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return colors[sum % colors.count]
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(initials)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(tint.gradient, in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    StatusDot(style: state, showSymbol: statusSymbols)
                }
            Text(connection.name).font(.caption).lineLimit(typeSize.isAccessibilitySize ? 3 : 1).multilineTextAlignment(.center)
            Text(isOffline ? String(localized: "Offline") : state.label).font(.caption2).detailText()
            if connection.secure == false {
                Label("Not secure", systemImage: "lock.open.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .opacity(isOffline ? (highContrast ? 0.75 : 0.4) : 1)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct StatusDot: View {
    let style: StatusStyle
    let showSymbol: Bool

    var body: some View {
        Circle()
            .fill(style.color)
            .frame(width: 20, height: 20)
            .overlay {
                if showSymbol {
                    Image(systemName: style.symbol)
                        .resizable().scaledToFit()
                        .fontWeight(.black)
                        .foregroundStyle(.black)
                        .padding(5)
                }
            }
            .overlay(Circle().stroke(Color(.secondarySystemGroupedBackground), lineWidth: 3))
    }
}
