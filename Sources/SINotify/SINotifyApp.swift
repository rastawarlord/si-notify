import SwiftUI

@main
struct SINotifyApp: App {
    init() {
        Alerts.setUp()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
