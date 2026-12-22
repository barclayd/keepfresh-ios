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
    static func sample(_ id: Int, _ name: String, days: Int = 5, place: StorageLocation = .fridge) -> InventoryItem {
        InventoryItem(
            id: id,
            createdAt: .now.addingTimeInterval(-86400),
            updatedAt: .now,
            status: .unopened,
            storageLocation: place,
            consumptionPrediction: 80,
            consumptionPredictionChangedAt: nil,
            expiryDate: Calendar.current.date(byAdding: .day, value: days, to: .now)!,
            expiryType: .UseBy,
            product: .sample(id, name))
    }
}

extension ShoppingItem {
    static func sample(_ id: Int, _ name: String, place: StorageLocation? = .fridge, isProduct: Bool = true) -> ShoppingItem {
        ShoppingItem(
            id: id,
            title: isProduct ? nil : name,
            createdAt: .now,
            updatedAt: .now,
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
        case inventory, list, updateInventory, add, complete, delete, session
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
        var updates: [(id: Int, request: UpdateInventoryItemRequest)] = []
        var sessions: [[Int]] = []
        var nextID = 100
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

    func getInventoryHistory(cursor _: Date?) async throws -> [InventoryItem] {
        []
    }

    func getInventoryPreview(categoryId _: Int, productId _: Int) async throws -> InventoryPreviewAndSuggestionsResponse {
        throw URLError(.badServerResponse)
    }

    func updateInventoryItem(for itemId: Int, _ request: UpdateInventoryItemRequest) async throws {
        try answer(.updateInventory) { $0.updates.append((itemId, request)) }
    }

    func getShoppingItems() async throws -> [ShoppingItem] {
        try answer(.list, \.shopping)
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
