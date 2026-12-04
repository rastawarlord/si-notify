import SwiftUI

// All messages, newest first.
struct MessagesView: View {
    let model: AppModel
    @State private var clearing: ClearRequest?  // Waiting for the user's answer.
    @State private var selection = Selection()
    @State private var filter = MessageFilter()

    private var shown: [ServerMessage] { filter.apply(model.messages) }
    // Only what is on screen can be acted on, so nothing hidden by a filter is touched.
    private var chosen: [ServerMessage] { selection.chosen(from: shown) }

    var body: some View {
        List {
            Section {
                ScreenTitle("Messages")
                if selection.isOn {
                    ButtonPair {
                        Button { selection.choose(shown) } label: { PairLabel(text: "Select all", symbol: "checkmark.circle") }
                            .disabled(chosen.count == shown.count)
                        Button { selection.start() } label: { PairLabel(text: "Select none", symbol: "circle") }
                            .disabled(chosen.isEmpty)
                    }
                } else {
                    ButtonPair {
                        // While searching or filtering, these two work on what is shown.
                        Button {
                            if filter.isOn {
                                model.acknowledge(ids: shown.filter { !$0.acked }.map(\.id))
                            } else {
                                model.acknowledge(all: true)
                            }
                        } label: { PairLabel(text: filter.isOn ? "Mark shown read" : "Mark all read", symbol: "checkmark") }
                            .disabled(filter.isOn ? shown.allSatisfy(\.acked) : model.unacked == 0)
                        Button { Task { clearing = await model.prepareClear(matching: filter) } } label: {
                            PairLabel(text: filter.isOn ? "Clear shown" : "Clear all", symbol: "xmark.bin")
                        }
                        // An older server without a trash can only be trusted to clear everything.
                        .disabled(shown.isEmpty || model.isPaused || (filter.isOn && !model.hasTrash))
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
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if model.messages.isEmpty {
                Text("No messages.").frame(maxWidth: .infinity).detailText()
            } else if shown.isEmpty {
                Text("No messages match.").frame(maxWidth: .infinity).detailText()
            }
            ForEach(shown) { message in
                if selection.isOn {
                    SelectableMessage(isSelected: selection.ids.contains(message.id), toggle: { selection.toggle(message.id) }) {
                        MessageText(message: message)
                    }
                } else {
                    MessageText(message: message)
                        .swipeActions(edge: .trailing) {
                            if model.hasTrash {
                                Button("Delete") { model.delete(message) }.tint(.red)
                            }
                        }
                        .swipeActions(edge: .leading) {
                            if !message.acked {
                                Button("Mark read") { model.acknowledge(ids: [message.id]) }.tint(.green)
                            }
                        }
                }
            }
        }
        .centeredTitleScreen("Messages")
        .scrollDismissesKeyboard(.immediately)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(selection.isOn ? "Done" : "Select") {
                    if selection.isOn { selection.stop() } else { selection.start() }
                }
                .disabled(!selection.isOn && model.messages.isEmpty)
            }
            if let count = model.trashCount {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        TrashView(model: model)
                    } label: {
                        Label("Trash", systemImage: "trash")
                    }
                    .accessibilityValue("\(count)")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selection.isOn {
                SelectionBar(count: chosen.count) {
                    Button {
                        model.acknowledge(ids: chosen.filter { !$0.acked }.map(\.id))
                        selection.stop()
                    } label: { PairLabel(text: "Mark read", symbol: "checkmark") }
                    .disabled(chosen.allSatisfy(\.acked))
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
                    // It stays in Trash after the offer goes.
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
    }
}

// Deleted messages: take them back, or delete them for good.
struct TrashView: View {
    let model: AppModel
    @State private var deleting: [String]?  // Waiting for the user's answer.
    @State private var selection = Selection()

    private var chosen: [ServerMessage] { selection.chosen(from: model.trash) }

    var body: some View {
        List {
            Section {
                ScreenTitle("Trash")
                Text("Kept \(ServerMessage.keepDays) days, then deleted forever.")
                    .font(.footnote)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .listRowBackground(Color.clear)
                    .detailText()
                if selection.isOn {
                    ButtonPair {
                        Button { selection.choose(model.trash) } label: { PairLabel(text: "Select all", symbol: "checkmark.circle") }
                            .disabled(chosen.count == model.trash.count)
                        Button { selection.start() } label: { PairLabel(text: "Select none", symbol: "circle") }
                            .disabled(chosen.isEmpty)
                    }
                } else {
                    ButtonPair {
                        Button { Task { await model.restore(ids: model.trash.map(\.id)) } } label: {
                            PairLabel(text: "Restore all", symbol: "arrow.uturn.backward")
                        }
                        .disabled(model.trash.isEmpty)
                        Button(role: .destructive) { deleting = model.trash.map(\.id) } label: {
                            PairLabel(text: "Empty Trash", symbol: "trash.slash")
                        }
                        .disabled(model.trash.isEmpty)
                    }
                }
            }
            if !model.trashNotice.isEmpty {
                Text(model.trashNotice).foregroundStyle(.orange)
            }
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if model.trash.isEmpty {
                Text("Trash is empty.").frame(maxWidth: .infinity).detailText()
            }
            ForEach(model.trash) { message in
                if selection.isOn {
                    SelectableMessage(isSelected: selection.ids.contains(message.id), toggle: { selection.toggle(message.id) }) {
                        trashed(message)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        trashed(message)
                        HStack {
                            Button("Restore") { Task { await model.restore(ids: [message.id]) } }
                            Spacer()
                            Button("Delete forever", role: .destructive) { deleting = [message.id] }
                        }
                        // Without a style of their own, a tap on the row would press both.
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .centeredTitleScreen("Trash")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selection.isOn ? "Done" : "Select") {
                    if selection.isOn { selection.stop() } else { selection.start() }
                }
                .disabled(!selection.isOn && model.trash.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selection.isOn {
                SelectionBar(count: chosen.count) {
                    Button {
                        let ids = chosen.map(\.id)
                        selection.stop()
                        Task { await model.restore(ids: ids) }
                    } label: { PairLabel(text: "Restore", symbol: "arrow.uturn.backward") }
                    .disabled(chosen.isEmpty)
                    Button(role: .destructive) { deleting = chosen.map(\.id) } label: {
                        PairLabel(text: "Delete forever", symbol: "trash.slash")
                    }
                    .disabled(chosen.isEmpty)
                }
            }
        }
        .alert("Delete forever?", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { ids in
            Button("Delete forever", role: .destructive) {
                selection.stop()
                Task { await model.deleteForever(ids: ids) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { ids in
            Text(ids.count == 1
                 ? "You can never get this message back."
                 : "You can never get these \(ids.count) messages back.")
        }
        .task { await model.loadTrash() }
        .refreshable { await model.loadTrash() }
    }

    private func trashed(_ message: ServerMessage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MessageText(message: message)
            Text(message.trashTimeLeft()).font(.caption).foregroundStyle(.orange)
        }
    }
}
