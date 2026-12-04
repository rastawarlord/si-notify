import Foundation
import UserNotifications

// Local alerts with an Acknowledge action. Phase 1 uses these for testing only.
// Web push (the Safari/Home Screen app) still delivers the real task alerts until APNs is set up.
enum Alerts {
    static let category = "TASK_MESSAGE"
    static let ackAction = "ACK"
    private static let delegate = AlertDelegate()

    static func setUp() {
        let ack = UNNotificationAction(identifier: ackAction, title: String(localized: "Acknowledge"), options: [])
        let taskCategory = UNNotificationCategory(
            identifier: category, actions: [ack], intentIdentifiers: [], options: []
        )
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([taskCategory])
        center.delegate = delegate
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func sendTest(title: String, body: String, id: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = ["id": id]
        let request = UNNotificationRequest(
            identifier: id,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        )
        try? await UNUserNotificationCenter.current().add(request)
    }
}

final class AlertDelegate: NSObject, UNUserNotificationCenterDelegate {
    // Show the banner and sound even while the app is open.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    // Acknowledge from the notification: tell the server, then clear this alert.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let id = response.notification.request.content.userInfo["id"] as? String
        if response.actionIdentifier == Alerts.ackAction, let id, let settings = Settings.load() {
            try? await APIClient(settings: settings).acknowledge(ids: [id])
        }
        center.removeDeliveredNotifications(withIdentifiers: [response.notification.request.identifier])
    }
}
