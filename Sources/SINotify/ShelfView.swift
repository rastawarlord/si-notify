import SwiftUI

// The two places a message can be put away: Trash (deleted, gone after 30 days) and Archive (kept).
// They look and work alike, so one screen serves both. What differs is described here.
enum Shelf {
    case trash, archive

    var title: LocalizedStringResource { self == .trash ? "Trash" : "Archive" }
    var empty: String { self == .trash ? String(localized: "Trash is empty.") : String(localized: "Archive is empty.") }
    var explanation: LocalizedStringResource {
        self == .trash ? "Kept \(ServerMessage.keepDays) days, then deleted forever." : "Kept until you delete them."
    }

    // Bringing messages back to the inbox.
    var back: LocalizedStringResource { self == .trash ? "Restore" : "Move to Messages" }
    var backAll: LocalizedStringResource { self == .trash ? "Restore all" : "Move all back" }
    var backShown: LocalizedStringResource { self == .trash ? "Restore shown" : "Move shown back" }

    // Removing them. From the trash there is no way back; from the archive they go to the trash.
    var remove: LocalizedStringResource { self == .trash ? "Delete forever" : "Delete" }
    var removeAll: LocalizedStringResource { self == .trash ? "Empty Trash" : "Delete all" }
    var removeShown: LocalizedStringResource { self == .trash ? "Delete shown forever" : "Delete shown" }

    var question: LocalizedStringResource { self == .trash ? "Delete forever?" : "Move to Trash?" }

    func warning(_ count: Int) -> String {
        switch self {
        case .trash:
            return count == 1 ? String(localized: "You can never get this message back.") : String(localized: "You can never get these \(count) messages back.")
        case .archive:
            return count == 1 ? String(localized: "This message moves to Trash for \(ServerMessage.keepDays) days.")
                : String(localized: "These \(count) messages move to Trash for \(ServerMessage.keepDays) days.")
        }
    }
}

// The Trash or the Archive: search and filter, bring back, or delete. One message at a time with the
// buttons under it, several with Select, or everything with the two buttons at the top. While a search
// or filter is on, the top buttons act only on the messages shown, and say so.
struct ShelfView: View {
    let model: AppModel
    let shelf: Shelf
    @State private var deleting: [String]?  // Waiting for the user's answer.
    @State private var selection = Selection()
    @State private var filter = MessageFilter()

    private var all: [ServerMessage] { shelf == .trash ? model.trash : model.archive }
    private var shown: [ServerMessage] { filter.apply(all) }
    // Only what is on screen can be acted on, so nothing hidden by a filter is touched.
    private var chosen: [ServerMessage] { selection.chosen(from: shown) }

    var body: some View {
        List {
            Section {
                ScreenTitle(shelf.title)
                Text(shelf.explanation)
                    .font(.footnote)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .listRowBackground(Color.clear)
                    .detailText()
                if selection.isOn {
                    ButtonPair {
                        Button { selection.choose(shown) } label: { PairLabel(text: "Select all", symbol: "checkmark.circle") }
                            .disabled(chosen.count == shown.count)
                        Button { selection.start() } label: { PairLabel(text: "Select none", symbol: "circle") }
                            .disabled(chosen.isEmpty)
                    }
                } else {
                    ButtonPair {
                        Button { bringBack(shown.map(\.id)) } label: {
                            PairLabel(text: filter.isOn ? shelf.backShown : shelf.backAll, symbol: "arrow.uturn.backward")
                        }
                        .disabled(shown.isEmpty)
                        Button(role: .destructive) { deleting = shown.map(\.id) } label: {
                            PairLabel(text: filter.isOn ? shelf.removeShown : shelf.removeAll, symbol: "trash.slash")
                        }
                        .disabled(shown.isEmpty)
                    }
                }
            }
            if !all.isEmpty || filter.isOn {
                Section {
                    FilterBar(filter: $filter, senders: filter.senders(in: all))
                    if filter.isOn {
                        HStack {
                            Text("Showing \(shown.count) of \(all.count)").font(.footnote).detailText()
                                .accessibilityIdentifier("showing")
                            Spacer()
                            Button("Clear filters") { filter = MessageFilter() }
                                .font(.footnote)
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            if !model.trashNotice.isEmpty {
                Text(model.trashNotice).foregroundStyle(.orange)
            }
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if all.isEmpty {
                Text(shelf.empty).frame(maxWidth: .infinity).detailText()
            } else if shown.isEmpty {
                Text("No messages match.").frame(maxWidth: .infinity).detailText()
            }
            ForEach(shown) { message in
                if selection.isOn {
                    SelectableMessage(isSelected: selection.ids.contains(message.id), toggle: { selection.toggle(message.id) }) {
                        text(message)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        text(message)
                        HStack {
                            Button(String(localized: shelf.back)) { bringBack([message.id]) }
                            Spacer()
                            Button(String(localized: shelf.remove), role: .destructive) { deleting = [message.id] }
                        }
                        // Without a style of their own, a tap on the row would press both.
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .centeredTitleScreen(shelf.title)
        .scrollDismissesKeyboard(.immediately)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selection.isOn ? String(localized: "Done") : String(localized: "Select")) {
                    if selection.isOn { selection.stop() } else { selection.start() }
                }
                .disabled(!selection.isOn && all.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selection.isOn {
                SelectionBar(count: chosen.count) {
                    ButtonPair {
                        Button {
                            let ids = chosen.map(\.id)
                            selection.stop()
                            bringBack(ids)
                        } label: { PairLabel(text: shelf.back, symbol: "arrow.uturn.backward") }
                        .disabled(chosen.isEmpty)
                        Button(role: .destructive) { deleting = chosen.map(\.id) } label: {
                            PairLabel(text: shelf.remove, symbol: "trash.slash")
                        }
                        .disabled(chosen.isEmpty)
                    }
                }
            }
        }
        .alert(String(localized: shelf.question), isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { ids in
            Button(String(localized: shelf.remove), role: .destructive) {
                selection.stop()
                Task {
                    if shelf == .trash { await model.deleteForever(ids: ids) } else { await model.deleteArchived(ids: ids) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { ids in
            Text(shelf.warning(ids.count))
        }
        .task { await load() }
        .refreshable { await load() }
        .onDisappear { model.clearNotices() }
    }

    private func load() async {
        if shelf == .trash { await model.loadTrash() } else { await model.loadArchive() }
    }

    private func bringBack(_ ids: [String]) {
        Task {
            if shelf == .trash { await model.restore(ids: ids) } else { await model.unarchive(ids: ids) }
        }
    }

    private func text(_ message: ServerMessage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MessageText(message: message)
            // Only the trash counts down.
            if shelf == .trash {
                Text(message.trashTimeLeft()).font(.caption).foregroundStyle(.orange)
            }
        }
    }
}
