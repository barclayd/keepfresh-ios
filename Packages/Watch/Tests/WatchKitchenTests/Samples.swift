import Foundation
import Models
import Networking
import Synchronization
@testable import WatchKitchen
import WatchSync

extension Product {
    static func sample(_ id: Int, _ name: String, categoryID: Int? = nil) -> Product {
        Product(
            id: id,
            name: name,
            unit: "pt",
            brand: .tesco,
            barcode: nil,
            amount: 2,
            category: CategoryDetails(
                icon: name.lowercased(),
                id: categoryID ?? id,
                name: name,
                pathDisplay: name,
                expiryType: .UseBy))
    }
}

extension InventoryItem {
    static func sample(
        _ id: Int,
        _ name: String,
        productID: Int? = nil,
        days: Int = 5,
        place: StorageLocation = .fridge,
        prediction: Int? = 80,
        updatedAt: Date = .now) -> InventoryItem
    {
        InventoryItem(
            id: id,
            createdAt: .now.addingTimeInterval(-86400),
            updatedAt: updatedAt,
            status: .unopened,
            storageLocation: place,
            consumptionPrediction: prediction ?? 100,
            consumptionPredictionChangedAt: nil,
            expiryDate: Calendar.current.date(byAdding: .day, value: days, to: .now)!,
            expiryType: .UseBy,
            product: .sample(productID ?? id, name))
    }
}

extension InventoryPreviewAndSuggestionsResponse {
    /// Food that was mostly eaten last time, and keeps for a week in the fridge or three months in the freezer.
    static func sample(usage: Double) throws -> Self {
        try JSONDecoder().decode(Self.self, from: Data("""
        {
          "predictions": {
            "productHistory": {"purchaseCount": 2, "consumedCount": 2, "usagePercentages": [], "medianUsage": \(usage)},
            "categoryHistory": {"purchaseCount": 2},
            "userBaseline": {"totalItemsCount": 2}
          },
          "suggestions": {
            "shelfLifeInDays": {"opened": {"fridge": 3}, "unopened": {"fridge": 7, "freezer": 90}},
            "expiryType": "Use By",
            "recommendedStorageLocation": "Fridge"
          }
        }
        """.utf8))
    }
}

extension ShoppingItem {
    static func sample(
        _ id: Int,
        _ name: String,
        place: StorageLocation? = .fridge,
        isProduct: Bool = true,
        updatedAt: Date = .now) -> ShoppingItem
    {
        ShoppingItem(
            id: id,
            title: isProduct ? nil : name,
            createdAt: .now,
            updatedAt: updatedAt,
            source: .user,
            status: .created,
            storageLocation: place,
            product: isProduct ? .sample(id, name) : nil)
    }
}

/// Stands in for the server, with a switch for losing the connection and a way to break single requests.
final class FakeServer: KitchenAPI {
    enum Connection {
        case working
        case offline
        /// The server does the work, but the reply never arrives.
        case dropsReplies
        case noPhone
        case refuses
    }

    enum Call {
        case inventory, history, preview, list, addInventory, updateInventory, add, complete, delete, session
    }

    enum Problem {
        case refuses
        case breaks
        /// The server does the work, then answers with an error.
        case breaksAfterwards
        /// The server does the work, but its reply makes no sense.
        case garbles
    }

    struct State {
        var inventory: [InventoryItem] = []
        var shopping: [ShoppingItem] = []
        var connection = Connection.working
        var problems: [Call: Problem] = [:]
        /// Newest first, like the server sends it.
        var history: [InventoryItem] = []
        var preview: InventoryPreviewAndSuggestionsResponse?
        var added: [AddInventoryItemRequest] = []
        var updates: [(id: Int, request: UpdateInventoryItemRequest)] = []
        var sessions: [[Int]] = []
        var nextID = 100
        /// Something that happens while the shopping list is on its way back, once.
        var duringList: (@Sendable () async -> Void)?
    }

    private let state: Mutex<State>

    init(inventory: [InventoryItem] = [], shopping: [ShoppingItem] = []) {
        state = Mutex(State(inventory: inventory, shopping: shopping))
    }

    subscript<Value: Sendable>(path: WritableKeyPath<State, Value> & Sendable) -> Value {
        get { state.withLock { $0[keyPath: path] } }
        set { state.withLock { $0[keyPath: path] = newValue } }
    }

    private func answer<Value: Sendable>(_ call: Call, _ work: @Sendable (inout State) -> Value) throws -> Value {
        try state.withLock { state in
            switch state.connection {
            case .working: break
            case .offline: throw URLError(.notConnectedToInternet)
            case .noPhone: throw AccessTokenError.phoneUnavailable
            case .refuses: throw APIError.httpError(statusCode: 422, responseBody: "")
            case .dropsReplies:
                _ = work(&state)
                throw URLError(.networkConnectionLost)
            }

            switch state.problems[call] {
            case nil: return work(&state)
            case .refuses: throw APIError.httpError(statusCode: 400, responseBody: "")
            case .breaks: throw APIError.httpError(statusCode: 500, responseBody: "")
            case .breaksAfterwards:
                _ = work(&state)
                throw APIError.httpError(statusCode: 500, responseBody: "")
            case .garbles:
                _ = work(&state)
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))
            }
        }
    }

    func getInventoryItems() async throws -> [InventoryItem] {
        try answer(.inventory, \.inventory)
    }

    func getInventoryHistory(cursor: Date?) async throws -> [InventoryItem] {
        try answer(.history) { state in
            Array(state.history.filter { $0.updatedAt < cursor ?? .distantFuture }.prefix(10))
        }
    }

    func getInventoryPreview(categoryId _: Int, productId _: Int) async throws -> InventoryPreviewAndSuggestionsResponse {
        guard let preview = try answer(.preview, \.preview) else { throw URLError(.badServerResponse) }
        return preview
    }

    func addInventoryItem(_ request: AddInventoryItemRequest) async throws -> AddInventoryItemResponse {
        try answer(.addInventory) { state in
            state.nextID += 1
            state.added.append(request)
            state.inventory.append(.sample(
                state.nextID,
                "Product \(request.productId)",
                productID: request.productId,
                place: request.item.storageLocation,
                prediction: request.item.consumptionPrediction))
            return AddInventoryItemResponse(inventoryItemId: state.nextID)
        }
    }

    func updateInventoryItem(for itemId: Int, _ request: UpdateInventoryItemRequest) async throws {
        try answer(.updateInventory) { $0.updates.append((itemId, request)) }
    }

    func getShoppingItems() async throws -> [ShoppingItem] {
        let items = try answer(.list, \.shopping)
        let meanwhile = state.withLock { state in
            defer { state.duringList = nil }
            return state.duringList
        }
        await meanwhile?()
        return items
    }

    func addShoppingItem(_ request: AddShoppingItemRequest) async throws -> [ShoppingItem] {
        try answer(.add) { state in
            state.nextID += 1
            let item = ShoppingItem(
                id: state.nextID,
                title: request.title,
                createdAt: .now,
                updatedAt: .now,
                source: request.source,
                status: .created,
                storageLocation: request.storageLocation,
                product: request.productId.map { .sample($0, "Product \($0)") })
            state.shopping.append(item)
            return [item]
        }
    }

    func updateShoppingItem(for shoppingItemId: Int, _: UpdateShoppingItemRequest) async throws {
        try answer(.complete) { state in state.shopping.removeAll { $0.id == shoppingItemId } }
    }

    func deleteGroceryItem(for itemId: Int) async throws {
        try answer(.delete) { state in state.shopping.removeAll { $0.id == itemId } }
    }

    func createShoppingSession(_ request: CreateShoppingSessionRequest) async throws -> [InventoryItem] {
        try answer(.session) { state in
            let ids = request.shoppingItems.map(\.shoppingItemId)
            state.sessions.append(ids)
            let bought = state.shopping.filter { ids.contains($0.id) }
            state.shopping.removeAll { ids.contains($0.id) }
            let items = bought.map { InventoryItem.sample($0.id + 1000, $0.product?.name ?? "") }
            state.inventory += items
            return items
        }
    }

    func getGenmoji(name _: String) async throws -> GenmojiGetResponse {
        throw URLError(.fileDoesNotExist)
    }
}
