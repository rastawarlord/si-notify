import SwiftUI

@main
struct SuperIntelligentPushApp: App {
    init() {
        Alerts.setUp()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
