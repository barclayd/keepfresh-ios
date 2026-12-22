import Models
import SwiftUI
import UserNotifications
import WatchKit
import WatchUI

/// Our own design for the iPhone's expiry notifications. watchOS needs a scene for each set of buttons one can have.
struct ExpiryNotifications: Scene {
    let status: InventoryItemStatus

    var body: some Scene {
        scene()
        scene("pantry")
        scene("fridge")
        scene("freezer")
        scene("pantry", "fridge")
        scene("pantry", "freezer")
        scene("fridge", "freezer")
    }

    private func scene(_ suggestions: String...) -> some Scene {
        WKNotificationScene(
            controller: ExpiryNotificationController.self,
            category: ExpiryNotification.category(status: status, suggestions: suggestions))
    }
}

final class ExpiryNotificationController: WKUserNotificationHostingController<ExpiryNotificationView?> {
    private var view: ExpiryNotificationView?

    override var body: ExpiryNotificationView? { view }

    override func didReceive(_ notification: UNNotification) {
        view = ExpiryNotificationView(notification.request.content)
    }
}
