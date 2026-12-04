import SwiftUI

// A centered page title, the same on every screen. It is in the list so it grows with large text sizes.
struct ScreenTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.largeTitle.bold())
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("title")
    }
}

extension View {
    // For screens that start with ScreenTitle. The bar keeps its name for the back button and VoiceOver,
    // but shows only buttons.
    func centeredTitleScreen(_ name: String) -> some View {
        navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                }
            }
            // Fills the bar and the status bar, so scrolled content doesn't run under the clock.
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .background(Color(uiColor: .systemGroupedBackground))
            }
    }
}

// Two actions side by side, stacked when the text is too large for that.
struct ButtonPair<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content }
            VStack(spacing: 8) { content }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }
}

struct PairLabel: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            // A list would otherwise show the picture alone.
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize()
            .frame(maxWidth: .infinity)
    }
}

// What a message says, in the inbox and in the trash.
struct MessageText: View {
    let message: ServerMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(message.title).font(.headline)
                Spacer()
                if !message.acked {
                    Circle().fill(.orange).frame(width: 8, height: 8).accessibilityLabel("Unread")
                }
            }
            if !message.body.isEmpty {
                MessageBody(content: message.body)
            }
            Text([message.source, message.displayDate].compactMap { $0 }.joined(separator: " · ")).font(.caption).detailText()
            if message.secure == false {
                Label("Sent without encryption", systemImage: "lock.open.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }
}
