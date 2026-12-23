import Models
import SwiftUI

enum Route: Hashable {
    case today
    case kitchen
    case place(StorageLocation)
    case item(InventoryItem.ID, among: StorageLocation?)
    case itemDetails(InventoryItem.ID)
    /// Food to put back in the kitchen, in the place it was opened from.
    case recent(StorageLocation?)
    case addToKitchen(Product, in: StorageLocation?)
    case shoppingList
    case add
    case shop
    case shoppingName(ShoppingItem.ID)
    case basket
    case basketDate(ShoppingItem.ID)
}

enum ItemSheet: Identifiable {
    case open(InventoryItem)
    case finish(InventoryItem)
    case move(InventoryItem, to: StorageLocation)

    var id: String {
        switch self {
        case let .open(item): "open-\(item.id)"
        case let .finish(item): "finish-\(item.id)"
        case let .move(item, place): "move-\(item.id)-\(place.id)"
        }
    }
}

@Observable
final class Navigator {
    var path: [Route] = [.today]
    var sheet: ItemSheet?

    func show(_ route: Route) {
        path.append(route)
    }

    /// Swaps the screen on top, so going back skips it.
    func replaceTop(with route: Route) {
        path = path.dropLast() + [route]
    }

    func goBack() {
        _ = path.popLast()
    }

    /// Goes back from a screen that has nothing left to show, wherever it is in the path.
    func leave(_ route: Route) {
        guard let index = path.lastIndex(of: route) else { return }
        path.removeSubrange(index...)
    }

    /// Goes back to wherever the shop was started from.
    func leaveShop() {
        guard let index = path.firstIndex(where: { $0 == .shop || $0 == .basket }) else { return }
        path.removeSubrange(index...)
    }

    /// Links from widgets: `keepfresh://watch/shop`, `keepfresh://watch/item/42`.
    func open(_ url: URL) {
        guard let link = KitchenLink(url) else { return }
        sheet = nil
        switch link {
        case .today: path = [.today]
        case .shop: path = [.shop]
        case let .item(id): path = [.today, .item(id, among: nil)]
        }
    }

    /// Goes to the item a notification was about, and on to whatever its button does.
    func open(_ item: InventoryItem, action: ExpiryNotification.Action?) {
        path = [.today, .item(item.id, among: nil)]
        sheet = switch action {
        case .open where item.status == .unopened: .open(item)
        case .finish: .finish(item)
        case let .move(place) where place != item.storageLocation: .move(item, to: place)
        default: nil
        }
    }
}

public enum KitchenLink: Equatable, Sendable {
    case today
    case shop
    case item(Int)

    public init?(_ url: URL) {
        guard url.scheme == "keepfresh", url.host() == "watch" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch (parts.first, parts.dropFirst().first.flatMap(Int.init)) {
        case ("today", _): self = .today
        case ("shop", _): self = .shop
        case let ("item", id?): self = .item(id)
        default: return nil
        }
    }

    public var url: URL {
        let path = switch self {
        case .today: "today"
        case .shop: "shop"
        case let .item(id): "item/\(id)"
        }
        return URL(string: "keepfresh://watch/\(path)")!
    }
}
