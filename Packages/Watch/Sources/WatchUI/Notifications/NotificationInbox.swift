import Models
import Observation
import UserNotifications

/// Holds on to the notification someone tapped until the app is ready to show the food it's about.
///
/// The iPhone handles any button that doesn't need the app open.
@Observable
public final class NotificationInbox: NSObject, UNUserNotificationCenterDelegate {
    struct Tap: Equatable {
        let inventoryItemId: InventoryItem.ID
        /// Nil when they tapped the notification itself.
        let action: ExpiryNotification.Action?
    }

    var tapped: Tap?

    public func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse) async
    {
        guard let notification = ExpiryNotification(userInfo: response.notification.request.content.userInfo) else { return }
        tapped = Tap(
            inventoryItemId: notification.inventoryItemId,
            action: ExpiryNotification.Action(identifier: response.actionIdentifier))
    }

    public func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification) async -> UNNotificationPresentationOptions
    {
        [.banner, .list, .sound]
    }
}
