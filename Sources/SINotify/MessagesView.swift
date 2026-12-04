import SwiftUI

// The inbox, the first place under the Messages tab.
//
// Order: pinned messages first under "Pinned", then the rest, newest first. Above the list are the
// Messages, Archive and Trash switch, two buttons for the whole list (Acknowledge all, Clear all) and
// the search and filter box.
//
// Gestures: swipe right for Acknowledge and Pin; swipe left for Delete and Archive; the button beside a
// message lists every action, including muting the sender. Holding a message, or "Select", chooses any
// number of messages for the bar at the bottom. While a filter is on, every action reaches only the
// messages on screen.
struct MessagesView: View {
    let model: AppModel
    @Binding var place: Place
    @State private var clearing: ClearRequest?  // Waiting for the user's answer.
    @State private var selection = Selection()
    @State private var filter = MessageFilter()
    @State private var copied: Copied?

    // What the filter lets through, pinned ones moved to the front.
    private var shown: [ServerMessage] {
        let found = filter.apply(model.messages)
        return found.filter(\.isPinned) + found.filter { !$0.isPinned }
    }
    private var pinnedShown: [ServerMessage] { shown.filter(\.isPinned) }
    private var otherShown: [ServerMessage] { shown.filter { !$0.isPinned } }
    // Only what is on screen can be acted on, so nothing hidden by a filter is touched.
    private var chosen: [ServerMessage] { selection.chosen(from: shown) }

    var body: some View {
        List {
            Section {
                ScreenTitle("Messages")
                PlaceSwitch(model: model, place: $place)
                if !selection.isOn {
                    ButtonPair {
                        // While searching or filtering, these two work on what is shown.
                        Button {
                            if filter.isOn {
                                model.acknowledge(ids: shown.filter { !$0.acked }.map(\.id))
                            } else {
                                model.acknowledge(all: true)
                            }
                        } label: { PairLabel(text: filter.isOn ? "Acknowledge shown" : "Acknowledge all", symbol: "checkmark") }
                            .disabled(filter.isOn ? shown.allSatisfy(\.acked) : model.unacked == 0)
                        Button { Task { clearing = await model.prepareClear(matching: filter) } } label: {
                            PairLabel(text: filter.isOn ? "Clear shown" : "Clear all", symbol: "xmark.bin")
                        }
                        // Pinned messages stay, so with only pins there is nothing to clear. An older
                        // server without a trash can only be trusted to clear everything.
                        .disabled(otherShown.isEmpty || model.isPaused || (filter.isOn && !model.hasTrash))
                    }
                }
            }
            if !model.messages.isEmpty || filter.isOn {
                Section {
                    FilterBar(filter: $filter, senders: filter.senders(in: model.messages))
                    if filter.isOn {
                        HStack {
                            Text("Showing \(shown.count) of \(model.messages.count)").font(.footnote).detailText()
                                .accessibilityIdentifier("showing")
                            Spacer()
                            Button("Clear filters") { filter = MessageFilter() }
                                .font(.footnote)
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            if !model.listNotice.isEmpty {
                Text(model.listNotice).foregroundStyle(.orange)
            }
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if model.messages.isEmpty {
                Text("No messages.").frame(maxWidth: .infinity).detailText()
            } else if shown.isEmpty {
                Text("No messages match.").frame(maxWidth: .infinity).detailText()
            }
            if !pinnedShown.isEmpty {
                Section("Pinned") {
                    ForEach(pinnedShown) { row($0) }
                }
            }
            Section {
                ForEach(otherShown) { row($0) }
            }
        }
        .centeredTitleScreen("Messages", middleTaken: selection.isOn)
        .scrollDismissesKeyboard(.immediately)
        .toolbar { SelectionToolbar(selection: $selection, shown: shown, canStart: !shown.isEmpty) }
        .safeAreaInset(edge: .bottom) {
            if selection.isOn {
                SelectionBar {
                    ButtonPair {
                        Button {
                            model.acknowledge(ids: chosen.filter { !$0.acked }.map(\.id))
                            selection.stop()
                        } label: { PairLabel(text: "Acknowledge", symbol: "checkmark") }
                        .disabled(chosen.allSatisfy(\.acked))
                        if model.hasArchive {
                            Button {
                                let ids = chosen.map(\.id)
                                selection.stop()
                                Task { await model.archive(ids: ids) }
                            } label: { PairLabel(text: "Archive", symbol: "archivebox") }
                            .disabled(chosen.isEmpty || model.isPaused)
                        }
                    }
                    ButtonPair {
                        if model.hasArchive {
                            // When everything chosen is already pinned, the button takes the pins off.
                            let unpin = !chosen.isEmpty && chosen.allSatisfy(\.isPinned)
                            Button {
                                let ids = chosen.map(\.id)
                                selection.stop()
                                Task { await model.setPinned(ids, !unpin) }
                            } label: { PairLabel(text: unpin ? "Unpin" : "Pin", symbol: unpin ? "pin.slash" : "pin") }
                            .disabled(chosen.isEmpty || model.isPaused)
                        }
                        ShareLink(item: sharedText(chosen)) { PairLabel(text: "Share", symbol: "square.and.arrow.up") }
                            .disabled(chosen.isEmpty)
                    }
                    ButtonPair {
                        Button {
                            copy(chosen)
                            selection.stop()
                        } label: { PairLabel(text: "Copy", symbol: "doc.on.doc") }
                        .disabled(chosen.isEmpty)
                        // An older server without a trash can't delete chosen messages safely.
                        if model.hasTrash {
                            Button(role: .destructive) {
                                if let question = model.deleteSelected(chosen) {
                                    clearing = question
                                } else {
                                    selection.stop()
                                }
                            } label: { PairLabel(text: "Delete", symbol: "trash") }
                            .disabled(chosen.isEmpty || model.isPaused)
                        }
                    }
                }
            } else if let copied {
                Text(copiedNotice(copied.count))
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .task(id: copied.id) {
                        try? await Task.sleep(for: .seconds(4))
                        if !Task.isCancelled { self.copied = nil }
                    }
            } else if let offer = model.undo {
                HStack {
                    Text(offer.text)
                    Spacer()
                    Button("Undo") { Task { await model.undoDelete() } }.bold()
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal)
                .padding(.bottom, 8)
                .task(id: offer.id) {
                    // The messages stay where they went after the offer goes.
                    try? await Task.sleep(for: .seconds(20))
                    if !Task.isCancelled { model.dismissUndo(offer.id) }
                }
            }
        }
        .alert(clearing?.title ?? "", isPresented: Binding(
            get: { clearing != nil },
            set: { if !$0 { clearing = nil } }
        ), presenting: clearing) { request in
            Button(request.button, role: .destructive) {
                model.clearMessages(request)
                selection.stop()
            }
            Button("Cancel", role: .cancel) {}
        } message: { request in
            Text(request.message)
        }
        .refreshable { await model.refresh() }
        .onDisappear { model.clearNotices() }
    }

    // One line of the list: a tick box while selecting, otherwise the message with its gestures.
    @ViewBuilder
    private func row(_ message: ServerMessage) -> some View {
        if selection.isOn {
            SelectableMessage(isSelected: selection.ids.contains(message.id), toggle: { selection.toggle(message.id) }) {
                MessageText(message: message)
            }
        } else {
            HStack(alignment: .top, spacing: 4) {
                MessageText(message: message)
                    .holdToSelect { selection.start(with: message.id) }
                Menu { menu(for: message) } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                // Without a style of its own, a tap anywhere on the row would open it.
                .buttonStyle(.borderless)
                .accessibilityLabel("More actions")
            }
                // The first button of each side is also what a long swipe does.
                .swipeActions(edge: .trailing) {
                    if model.hasTrash {
                        Button("Delete") { askOrDelete(message) }.tint(.red)
                    }
                    if model.hasArchive {
                        Button("Archive") { Task { await model.archive(ids: [message.id]) } }.tint(.indigo)
                    }
                }
                .swipeActions(edge: .leading) {
                    if !message.acked {
                        Button("Acknowledge") { model.acknowledge(ids: [message.id]) }.tint(.green)
                    }
                    if model.hasArchive {
                        Button(message.isPinned ? String(localized: "Unpin") : String(localized: "Pin")) {
                            Task { await model.setPinned([message.id], !message.isPinned) }
                        }
                        .tint(.orange)
                    }
                }
        }
    }

    private func copy(_ messages: [ServerMessage]) {
        UIPasteboard.general.string = sharedText(messages)
        copied = Copied(count: messages.count)
    }

    // The button beside a message: every action in words, for those who don't swipe.
    @ViewBuilder
    private func menu(for message: ServerMessage) -> some View {
        if !message.acked {
            Button { model.acknowledge(ids: [message.id]) } label: { Label("Acknowledge", systemImage: "checkmark") }
        }
        ShareLink(item: sharedText([message])) { Label("Share", systemImage: "square.and.arrow.up") }
        Button { copy([message]) } label: { Label("Copy", systemImage: "doc.on.doc") }
        if model.hasArchive {
            Button { Task { await model.setPinned([message.id], !message.isPinned) } } label: {
                Label(message.isPinned ? String(localized: "Unpin message") : String(localized: "Pin message"), systemImage: message.isPinned ? "pin.slash" : "pin")
            }
            Button { Task { await model.archive(ids: [message.id]) } } label: { Label("Archive message", systemImage: "archivebox") }
        }
        if model.muting != nil, let sender = message.source, !sender.isEmpty {
            let muted = model.isMuted(sender)
            Button { Task { await model.setMuted(sender, !muted) } } label: {
                Label(muted ? String(localized: "Unmute \(sender)") : String(localized: "Mute \(sender)"), systemImage: muted ? "bell" : "bell.slash")
            }
        }
        if model.hasTrash {
            Button(role: .destructive) { askOrDelete(message) } label: { Label("Delete message", systemImage: "trash") }
        }
    }

    // Deletes at once, or shows the question for a pinned message.
    private func askOrDelete(_ message: ServerMessage) {
        if let question = model.delete(message) { clearing = question }
    }
}

// "Copied" is shown for a few seconds; a new copy starts the time again.
private struct Copied {
    let id = UUID()
    let count: Int
}
