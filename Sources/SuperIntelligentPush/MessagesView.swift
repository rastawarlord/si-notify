import SwiftUI

// All messages, newest first.
struct MessagesView: View {
    let model: AppModel
    @State private var clearing: ClearRequest?  // Waiting for the user's answer.

    var body: some View {
        List {
            Section {
                ScreenTitle("Messages")
                ButtonPair {
                    Button { model.acknowledge(all: true) } label: { PairLabel(text: "Mark all read", symbol: "checkmark") }
                        .disabled(model.unacked == 0)
                    Button { Task { clearing = await model.prepareClear() } } label: { PairLabel(text: "Clear all", symbol: "xmark.bin") }
                        .disabled(model.messages.isEmpty || model.isPaused)
                }
            }
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if model.messages.isEmpty {
                Text("No messages.").frame(maxWidth: .infinity).detailText()
            }
            ForEach(model.messages) { message in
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
        .centeredTitleScreen("Messages")
        .toolbar {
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
            if let offer = model.undo {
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
            Button(request.button, role: .destructive) { model.clearMessages(request) }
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
            if !model.trashNotice.isEmpty {
                Text(model.trashNotice).foregroundStyle(.orange)
            }
            if !model.error.isEmpty {
                Text(model.error).foregroundStyle(.red)
            } else if model.trash.isEmpty {
                Text("Trash is empty.").frame(maxWidth: .infinity).detailText()
            }
            ForEach(model.trash) { message in
                VStack(alignment: .leading, spacing: 10) {
                    MessageText(message: message)
                    Text(message.trashTimeLeft()).font(.caption).foregroundStyle(.orange)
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
        .centeredTitleScreen("Trash")
        .alert("Delete forever?", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { ids in
            Button("Delete forever", role: .destructive) { Task { await model.deleteForever(ids: ids) } }
            Button("Cancel", role: .cancel) {}
        } message: { ids in
            Text(ids.count == 1
                 ? "You can never get this message back."
                 : "You can never get these \(ids.count) messages back.")
        }
        .task { await model.loadTrash() }
        .refreshable { await model.loadTrash() }
    }
}
