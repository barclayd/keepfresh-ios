import Foundation
import Models

/// A change made on the watch that the server hasn't confirmed yet.
public struct PendingChange: Codable, Sendable, Identifiable {
    public enum Action: Codable, Sendable {
        case updateInventory(id: Int, request: UpdateInventoryItemRequest)
        case addShopping(temporaryID: Int, request: AddShoppingItemRequest)
        case removeShopping(id: Int)
        /// For things with nowhere to live in the kitchen, such as kitchen roll.
        case completeShopping(id: Int)
        case finishShop(CreateShoppingSessionRequest)
    }

    public let id: UUID
    public internal(set) var action: Action
    /// Set before the first attempt. If it is already set, the server may have acted on this change
    /// without us hearing back, so anything that adds something has to check first.
    var wasAttempted = false

    init(_ action: Action) {
        id = UUID()
        self.action = action
    }

    var isFinishedShop: Bool {
        if case .finishShop = action { true } else { false }
    }

    /// Swaps the placeholder id of an item added offline for the one the server gave it.
    mutating func replaceShoppingID(_ old: Int, with new: Int) {
        switch action {
        case let .removeShopping(id) where id == old:
            action = .removeShopping(id: new)
        case let .completeShopping(id) where id == old:
            action = .completeShopping(id: new)
        case let .finishShop(request):
            action = .finishShop(CreateShoppingSessionRequest(
                createdAt: request.createdAt,
                updatedAt: request.updatedAt,
                shoppingItems: request.shoppingItems.map {
                    ShoppingSessionItem(shoppingItemId: $0.shoppingItemId == old ? new : $0.shoppingItemId, expiryDate: $0.expiryDate)
                }))
        default:
            break
        }
    }
}
