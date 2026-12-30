import Models
import Networking

/// The calls that keep the shopping list in step with the server, so tests can stand in for it.
protocol ShoppingItemsAPI: Sendable {
    func getShoppingItems() async throws -> [ShoppingItem]
    func addShoppingItem(_ request: AddShoppingItemRequest) async throws -> [ShoppingItem]
    func updateShoppingItem(for shoppingItemId: Int, _ request: UpdateShoppingItemRequest) async throws
    func deleteGroceryItem(for itemId: Int) async throws
}

extension KeepFreshAPI: ShoppingItemsAPI {}
