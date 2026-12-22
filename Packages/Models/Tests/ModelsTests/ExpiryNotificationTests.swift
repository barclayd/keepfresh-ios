import Models
import Testing

@Suite("Expiry notifications")
struct ExpiryNotificationTests {
    @Test("Buttons keep the names already on people's phones", arguments: [
        (ExpiryNotification.Action.open, "MARK_AS_OPEN"),
        (.finish, "MARK_AS_DONE"),
        (.move(.pantry), "MOVE_TO_PANTRY"),
        (.move(.fridge), "MOVE_TO_FRIDGE"),
        (.move(.freezer), "MOVE_TO_FREEZER"),
    ])
    func buttonsKeepTheirNames(action: ExpiryNotification.Action, identifier: String) {
        #expect(action.identifier == identifier)
        #expect(ExpiryNotification.Action(identifier: identifier) == action)
    }

    @Test("A tap on the notification itself isn't a button")
    func aTapIsNotAButton() {
        #expect(ExpiryNotification.Action(identifier: "com.apple.UNNotificationDefaultActionIdentifier") == nil)
    }

    @Test("The category names the status and each place", arguments: [
        (InventoryItemStatus.opened, [String](), "FOOD_EXPIRING_opened_"),
        (.unopened, ["pantry"], "FOOD_EXPIRING_unopened_pantry"),
        (.unopened, ["fridge", "freezer"], "FOOD_EXPIRING_unopened_fridge_freezer"),
    ])
    func theCategoryNamesTheStatusAndEachPlace(status: InventoryItemStatus, suggestions: [String], category: String) {
        #expect(ExpiryNotification.category(status: status, suggestions: suggestions) == category)
    }

    @Test("Reads what the server sends")
    func readsWhatTheServerSends() {
        let notification = ExpiryNotification(userInfo: ["inventoryItemId": 42, "genmojiId": "bread", "status": "unopened"])
        #expect(notification?.inventoryItemId == 42)
        #expect(notification?.genmojiId == "bread")
        #expect(ExpiryNotification(userInfo: ["genmojiId": "bread"]) == nil)
    }
}
