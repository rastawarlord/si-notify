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
    // but shows only buttons. A screen that puts something else in the middle of the bar says so.
    func centeredTitleScreen(_ name: LocalizedStringResource, middleTaken: Bool = false) -> some View {
        navigationTitle(Text(name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !middleTaken {
                    ToolbarItem(placement: .principal) {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    }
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
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 8) { content }
            .padding()
            .background(.regularMaterial)
            // Its buttons share some names with the switch at the top; this tells them apart.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("selectionBar")
    }
}

// The bar at the top while choosing: Cancel, how many are chosen, and Select all.
struct SelectionToolbar: ToolbarContent {
    @Binding var selection: Selection
    let shown: [ServerMessage]
    var canStart: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(selection.isOn ? String(localized: "Cancel") : String(localized: "Select")) {
                if selection.isOn { selection.stop() } else { selection.start() }
            }
            .disabled(!selection.isOn && !canStart)
        }
        if selection.isOn {
            ToolbarItem(placement: .principal) {
                Text("\(selection.chosen(from: shown).count) selected").font(.headline).accessibilityIdentifier("selected")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Select all") { selection.choose(shown) }
                    .disabled(selection.chosen(from: shown).count == shown.count)
            }
        }
    }
}

extension View {
    // Holding a message starts choosing, with that message chosen. VoiceOver offers the same as "Select".
    func holdToSelect(_ action: @escaping () -> Void) -> some View {
        contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 0.5, perform: action)
            .accessibilityAction(named: Text("Select"), action)
    }
}

// Turns choosing on and off, and keeps what is chosen.
struct Selection {
    private(set) var isOn = false
    private(set) var ids: Set<String> = []

    mutating func start(with id: String? = nil) { isOn = true; ids = id.map { [$0] } ?? [] }
    mutating func stop() { isOn = false; ids = [] }
    // Unticking the last one ends choosing.
    mutating func toggle(_ id: String) {
        if ids.remove(id) == nil { ids.insert(id) } else if ids.isEmpty { stop() }
    }
    mutating func choose(_ all: [ServerMessage]) { ids = Set(all.map(\.id)) }

    // The chosen ones that are still in the list, in the list's order.
    func chosen(from list: [ServerMessage]) -> [ServerMessage] { list.filter { ids.contains($0.id) } }
}

// The text Share and Copy hand on: title, body and time, with a blank line between messages.
func sharedText(_ messages: [ServerMessage]) -> String {
    messages.map { [$0.title, $0.body, $0.fullDate].filter { !$0.isEmpty }.joined(separator: "\n") }
        .joined(separator: "\n\n")
}

func copiedNotice(_ count: Int) -> String {
    count == 1 ? String(localized: "Copied 1 message") : String(localized: "Copied \(count) messages")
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

// The three places under the Messages tab.
enum Place: CaseIterable { case messages, archive, trash }

// Shows one place at a time. Changing place builds the screen anew, so a selection or a filter never
// carries over to messages that were not on screen when it was made.
struct MessagesTab: View {
    let model: AppModel
    @State private var place = Place.messages

    var body: some View {
        switch shownPlace {
        case .messages: MessagesView(model: model, place: $place)
        case .archive: ShelfView(model: model, shelf: .archive, place: $place)
        case .trash: ShelfView(model: model, shelf: .trash, place: $place)
        }
    }

    // An older server may have no archive or no trash.
    private var shownPlace: Place {
        switch place {
        case .archive where !model.hasArchive, .trash where !model.hasTrash: .messages
        default: place
        }
    }
}

// The Messages, Archive and Trash switch, as a row under the title.
struct PlaceSwitch: View {
    let model: AppModel
    @Binding var place: Place

    var body: some View {
        if model.hasArchive || model.hasTrash {
            Picker("Show", selection: $place) {
                Text("Messages").tag(Place.messages)
                if model.hasArchive { Text("Archive").tag(Place.archive) }
                if model.hasTrash { Text("Trash").tag(Place.trash) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("places")
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        }
    }
}
