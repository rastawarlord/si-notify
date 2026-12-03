import Foundation
import Observation

// Message state shared by the Home and Messages tabs.
@MainActor
@Observable
final class AppModel {
    let settings: Settings
    private(set) var messages: [ServerMessage] = []
    private(set) var unacked = 0
    private(set) var connections: [Connection] = []
    private(set) var error = ""
    private(set) var lastUpdated: Date?

    init(settings: Settings) {
        self.settings = settings
    }

    func refresh() async {
        do {
            let response = try await APIClient(settings: settings).fetchMessages()
            messages = response.messages
            unacked = response.unacked
            connections = response.connections ?? []
            error = ""
            lastUpdated = Date()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func acknowledge(ids: [String] = [], all: Bool = false) {
        Task {
            do {
                try await APIClient(settings: settings).acknowledge(ids: ids, all: all)
                await refresh()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
