import SwiftUI

// Where SI Notify starts. Alerts are set up before the first screen, so that a tap on a notification's
// button is handled even when it is what opened the app. ContentView decides what to show.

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
