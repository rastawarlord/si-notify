import SwiftUI

// A centered page title, the same on every screen. It is in the list so it grows with large text sizes.
struct ScreenTitle: View {
    let text: LocalizedStringResource

    // A resource, so a literal at the call site is translated.
    init(_ text: LocalizedStringResource) { self.text = text }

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
    func centeredTitleScreen(_ name: LocalizedStringResource) -> some View {
        navigationTitle(Text(name))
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
    let text: LocalizedStringResource
    let symbol: String

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: symbol) }
            // A list would otherwise show the picture alone.
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize()
            .frame(maxWidth: .infinity)
    }
}

// A message with a tick box, while choosing several. Any of them, in any order.
struct SelectableMessage<Content: View>: View {
    let isSelected: Bool
    var toggle: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                content
                    // A tap chooses the message; links wait until choosing is over.
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// What to do with the chosen messages, at the bottom of the screen. The content is one or more
// ButtonPair rows.
struct SelectionBar<Content: View>: View {
    let count: Int
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 8) {
            Text("\(count) selected").font(.footnote).accessibilityIdentifier("selected")
            content
        }
        .padding()
        .background(.regularMaterial)
    }
}

// Turns choosing on and off, and keeps what is chosen.
struct Selection {
    private(set) var isOn = false
    private(set) var ids: Set<String> = []

    mutating func start() { isOn = true; ids = [] }
    mutating func stop() { isOn = false; ids = [] }
    mutating func toggle(_ id: String) { if ids.remove(id) == nil { ids.insert(id) } }
    mutating func choose(_ all: [ServerMessage]) { ids = Set(all.map(\.id)) }

    // The chosen ones that are still in the list, in the list's order.
    func chosen(from list: [ServerMessage]) -> [ServerMessage] { list.filter { ids.contains($0.id) } }
}

// What a message says, in the inbox and in the trash.
struct MessageText: View {
    let message: ServerMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if message.isPinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(.orange).accessibilityLabel("Pinned")
                }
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
            if let silence = message.silentText {
                Label(silence, systemImage: "bell.slash").font(.caption).detailText()
            }
            if message.secure == false {
                Label("Sent without encryption", systemImage: "lock.open.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }
}
