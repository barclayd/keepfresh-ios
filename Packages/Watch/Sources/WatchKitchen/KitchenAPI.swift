import Foundation
import Models
import Networking

/// The parts of the KeepFresh API the watch uses.
public protocol KitchenAPI: Sendable {
    func getInventoryItems() async throws -> [InventoryItem]
    func getInventoryHistory(cursor: Date?) async throws -> [InventoryItem]
    func getInventoryPreview(categoryId: Int, productId: Int) async throws -> InventoryPreviewAndSuggestionsResponse
    func addInventoryItem(_ request: AddInventoryItemRequest) async throws -> AddInventoryItemResponse
    func updateInventoryItem(for itemId: Int, _ request: UpdateInventoryItemRequest) async throws

    func getShoppingItems() async throws -> [ShoppingItem]
    func addShoppingItem(_ request: AddShoppingItemRequest) async throws -> [ShoppingItem]
    func updateShoppingItem(for shoppingItemId: Int, _ request: UpdateShoppingItemRequest) async throws
    func deleteGroceryItem(for itemId: Int) async throws
    func createShoppingSession(_ request: CreateShoppingSessionRequest) async throws -> [InventoryItem]

    func getGenmoji(name: String) async throws -> GenmojiGetResponse
}

extension KeepFreshAPI: KitchenAPI {}
