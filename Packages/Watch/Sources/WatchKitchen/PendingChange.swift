import Foundation
import Models

/// A change made on the watch that the server hasn't confirmed yet.
public struct PendingChange: Codable, Sendable, Identifiable {
    public enum Action: Codable, Sendable {
        case updateInventory(id: Int, request: UpdateInventoryItemRequest)
        case addInventory(temporaryID: Int, categoryID: Int, request: AddInventoryItemRequest)
        case addShopping(temporaryID: Int, request: AddShoppingItemRequest)
        case removeShopping(id: Int)
        /// For things with nowhere to live in the kitchen, such as kitchen roll.
        case completeShopping(id: Int)
        case finishShop(CreateShoppingSessionRequest)
    }

    public let id: UUID
    public internal(set) var action: Action
    /// The change that led to this one, such as the milk being finished putting more on the list.
    /// If that didn't happen, neither should this.
    let cause: UUID?
    /// What was on the shopping list before the first attempt. Once it's set, the server may have acted
    /// on this change without us hearing back, so anything that adds something has to check first.
    var listBefore: Set<ShoppingItem.ID>?
    /// What was in the kitchen before the first attempt, to check the same way.
    var inventoryBefore: Set<InventoryItem.ID>?
    /// How often the server has failed on this change while everything else worked, and since when.
    private(set) var failures = 0
    private(set) var failingSince: Date?

    init(_ action: Action, cause: UUID? = nil) {
        id = UUID()
        self.action = action
        self.cause = cause
    }

    var isFinishedShop: Bool {
        if case .finishShop = action { true } else { false }
    }

    func addsShoppingItem(_ id: ShoppingItem.ID) -> Bool {
        if case let .addShopping(temporaryID, _) = action { temporaryID == id } else { false }
    }

    func addsInventoryItem(_ id: InventoryItem.ID) -> Bool {
        if case let .addInventory(temporaryID, _, _) = action { temporaryID == id } else { false }
    }

    func updatesInventoryItem(_ id: InventoryItem.ID) -> Bool {
        if case let .updateInventory(itemID, _) = action { itemID == id } else { false }
    }

    mutating func recordFailure(now: Date = Date()) {
        failures += 1
        failingSince = failingSince ?? now
    }

    /// Whether this has failed often enough, for long enough, to be holding up everything behind it.
    func isStuck(after patience: TimeInterval, now: Date = Date()) -> Bool {
        guard let failingSince else { return false }
        return failures >= 3 && now.timeIntervalSince(failingSince) >= patience
    }

    /// Swaps the placeholder id of an item added offline for the one the server gave it.
    mutating func replaceShoppingID(_ old: Int, with new: Int) {
        switch action {
        case let .removeShopping(id) where id == old:
            action = .removeShopping(id: new)
        case let .completeShopping(id) where id == old:
            action = .completeShopping(id: new)
        case let .finishShop(request):
            action = .finishShop(request.with(request.shoppingItems.map {
                ShoppingSessionItem(shoppingItemId: $0.shoppingItemId == old ? new : $0.shoppingItemId, expiryDate: $0.expiryDate)
            }))
        default:
            break
        }
    }

    /// The same for food added to the kitchen, which may have been opened, moved or finished since.
    mutating func replaceInventoryID(_ old: Int, with new: Int) {
        if case let .updateInventory(id, request) = action, id == old {
            action = .updateInventory(id: new, request: request)
        }
    }

    /// This change without a shopping item that never made it to the server, or nil if that was all of it.
    func without(shoppingID: Int) -> PendingChange? {
        switch action {
        case let .removeShopping(id), let .completeShopping(id):
            return id == shoppingID ? nil : self
        case let .finishShop(request):
            let items = request.shoppingItems.filter { $0.shoppingItemId != shoppingID }
            guard !items.isEmpty else { return nil }
            var change = self
            change.action = .finishShop(request.with(items))
            return change
        case .updateInventory, .addInventory, .addShopping:
            return self
        }
    }
}

extension CreateShoppingSessionRequest {
    func with(_ shoppingItems: [ShoppingSessionItem]) -> CreateShoppingSessionRequest {
        CreateShoppingSessionRequest(createdAt: createdAt, updatedAt: updatedAt, shoppingItems: shoppingItems)
    }
}
