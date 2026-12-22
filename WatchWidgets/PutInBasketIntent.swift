import AppIntents
import WatchKitchen
import WidgetKit

/// Ticks something off from the Smart Stack without opening the app. The basket lives on the watch, so there's nothing to send.
struct PutInBasketIntent: AppIntent {
    static let title: LocalizedStringResource = "Put in basket"
    static let isDiscoverable = false

    @Parameter(title: "Item") var itemID: Int

    init() {}

    init(itemID: Int) {
        self.itemID = itemID
    }

    func perform() async throws -> some IntentResult {
        let file = KitchenFile.shared()
        var kitchen = file.load()
        kitchen.setInBasket(true, id: itemID)
        file.save(kitchen)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
