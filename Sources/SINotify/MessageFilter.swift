import SwiftUI

// What to show in Messages: words to search for, unread only, one sender.
struct MessageFilter: Equatable {
    var text = ""
    var unreadOnly = false
    var sender: String?

    private var words: [Substring] { text.split(whereSeparator: \.isWhitespace) }

    var isOn: Bool { !words.isEmpty || unreadOnly || sender != nil }

    // Every word has to be somewhere in the title, text or sender. Capitals and accents don't matter.
    func apply(_ list: [ServerMessage]) -> [ServerMessage] {
        guard isOn else { return list }
        return list.filter { message in
            (!unreadOnly || !message.acked)
                && (sender == nil || message.source == sender)
                && words.allSatisfy { word in
                    [message.title, message.body, message.source ?? ""].contains { $0.localizedStandardContains(word) }
                }
        }
    }

    // Who has sent something, for the menu. The chosen one stays listed after its messages are gone.
    func senders(in list: [ServerMessage]) -> [String] {
        var names = Set(list.compactMap(\.source))
        if let sender { names.insert(sender) }
        names.remove("")
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

// The search box and the filter menu.
struct FilterBar: View {
    @Binding var filter: MessageFilter
    let senders: [String]

    private var menuIsOn: Bool { filter.unreadOnly || filter.sender != nil }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search messages", text: $filter.text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !filter.text.isEmpty {
                Button { filter.text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(minWidth: 32, minHeight: 32)
                }
                .accessibilityLabel("Clear search")
            }
            Menu {
                Toggle("Unread only", isOn: $filter.unreadOnly)
                Picker("Sender", selection: $filter.sender) {
                    Text("All senders").tag(String?.none)
                    ForEach(senders, id: \.self) { Text($0).tag(String?.some($0)) }
                }
            } label: {
                Image(systemName: menuIsOn ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.title3)
                    .frame(minWidth: 44, minHeight: 32)
            }
            .accessibilityLabel("Filter")
            .accessibilityValue(menuIsOn ? String(localized: "On") : String(localized: "Off"))
        }
        // Without this, a tap anywhere on the row would press the buttons in it.
        .buttonStyle(.borderless)
    }
}
