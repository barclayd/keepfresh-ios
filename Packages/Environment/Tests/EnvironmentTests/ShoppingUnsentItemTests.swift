@testable import Environment
import Foundation
import Models
import Testing

/// Answers as the real server does, but only once `holdsReplies` is false.
@MainActor
private final class FakeServer: ShoppingItemsAPI {
    var rows: [ShoppingItem] = []
    var added: [AddShoppingItemRequest] = []
    var updatedIds: [Int] = []
    var deletedIds: [Int] = []
    var isOffline = false
    var holdsReplies = false
    var losesReplies = false
    private var nextId = 100

    var titles: [String?] { rows.map(\.title) }

    func getShoppingItems() async throws -> [ShoppingItem] {
        if isOffline { throw URLError(.notConnectedToInternet) }
        return rows
    }

    func addShoppingItem(_ request: AddShoppingItemRequest) async throws -> [ShoppingItem] {
        added.append(request)
        if isOffline { throw URLError(.notConnectedToInternet) }
        let row = ShoppingItem(
            id: nextId, title: request.title, createdAt: Date(), updatedAt: Date(),
            source: request.source, status: .created, storageLocation: request.storageLocation, product: nil)
        nextId += 1
        rows.append(row)
        while holdsReplies {
            try await Task.sleep(for: .milliseconds(1))
        }
        if losesReplies { throw URLError(.networkConnectionLost) }
        return [row]
    }

    func updateShoppingItem(for shoppingItemId: Int, _ request: UpdateShoppingItemRequest) async throws {
        updatedIds.append(shoppingItemId)
        if isOffline { throw URLError(.notConnectedToInternet) }
        // The server says yes even if there's no such row.
        guard let index = rows.firstIndex(where: { $0.id == shoppingItemId }) else { return }
        if let title = request.title, !title.isEmpty { rows[index].title = title }
        if let storageLocation = request.storageLocation { rows[index].storageLocation = storageLocation }
        rows[index].updatedAt = Date()
    }

    func deleteGroceryItem(for itemId: Int) async throws {
        deletedIds.append(itemId)
        if isOffline { throw URLError(.notConnectedToInternet) }
        guard rows.contains(where: { $0.id == itemId }) else { throw URLError(.badServerResponse) }
        rows.removeAll { $0.id == itemId }
    }
}

@Suite(.serialized)
@MainActor
struct ShoppingUnsentItemTests {
    private let server = FakeServer()
    private let shopping = Shopping()

    init() {
        shopping.items = []
        shopping.itemsAPI = server
    }

    private func wait(until condition: () -> Bool) async {
        for _ in 0 ..< 1000 where !condition() {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }

    /// Long enough for anything that's going to be sent to have been.
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(50))
    }

    /// Adds an item that the server is still answering for.
    private func addHeldItem() async throws -> UUID {
        server.holdsReplies = true
        shopping.addItemWithoutStorageLocation()
        await wait { !server.rows.isEmpty }
        return try #require(shopping.items.last?.uuid)
    }

    /// Adds an item with no signal, then names it.
    private func addUnsentItem(title: String) async throws -> UUID {
        server.isOffline = true
        let attempts = server.added.count
        shopping.addItemWithoutStorageLocation()
        await wait { server.added.count > attempts }
        await settle()
        let uuid = try #require(shopping.items.last?.uuid)
        shopping.updateItemByUUID(uuid: uuid, title: title)
        await settle()
        return uuid
    }

    // MARK: Before the add returns

    @Test func nameTypedBeforeTheAddReturnsReachesTheRealRow() async throws {
        let uuid = try await addHeldItem()

        shopping.updateItemByUUID(uuid: uuid, title: "Mil")
        shopping.updateItemByUUID(uuid: uuid, title: "Milk")
        await settle()
        server.holdsReplies = false
        await wait { server.titles == ["Milk"] }
        await settle()

        #expect(server.titles == ["Milk"])
        #expect(server.updatedIds == [100])
        #expect(server.added.count == 1)
        #expect(shopping.items.map(\.id) == [100])
        #expect(shopping.items.first?.title == "Milk")
        #expect(shopping.items.first?.uuid == uuid)
    }

    @Test func deleteBeforeTheAddReturnsRemovesTheRealRow() async throws {
        let uuid = try await addHeldItem()

        shopping.deleteItemByUUID(uuid: uuid)
        await settle()
        server.holdsReplies = false
        await wait { server.rows.isEmpty }

        #expect(server.rows.isEmpty)
        #expect(server.deletedIds == [100])
        #expect(shopping.items.isEmpty)
    }

    @Test func swipeDeleteBeforeTheAddReturnsRemovesTheRealRow() async throws {
        _ = try await addHeldItem()

        try shopping.deleteItem(id: #require(shopping.items.first?.id))
        await settle()
        #expect(shopping.items.isEmpty)
        server.holdsReplies = false
        await wait { server.rows.isEmpty }

        #expect(server.rows.isEmpty)
        #expect(server.deletedIds == [100])
    }

    @Test func tickingOffBeforeTheAddReturnsLeavesNothingOnTheList() async throws {
        let uuid = try await addHeldItem()

        shopping.updateItemWithoutStorageLocationStatus(uuid: uuid, to: .completed)
        await settle()
        server.holdsReplies = false
        await wait { server.rows.isEmpty }

        #expect(server.rows.isEmpty)
        #expect(shopping.items.isEmpty)
    }

    @Test func fetchBeforeTheAddReturnsLeavesOneNamedItem() async throws {
        let uuid = try await addHeldItem()
        shopping.updateItemByUUID(uuid: uuid, title: "Milk")

        await shopping.fetchItems()
        server.holdsReplies = false
        await wait { server.titles == ["Milk"] }
        await settle()

        #expect(server.titles == ["Milk"])
        #expect(shopping.items.map(\.id) == [100])
        #expect(shopping.items.first?.title == "Milk")
    }

    // MARK: After the add fails

    @Test func failedAddIsSentAgainOnceWithItsNameAtTheNextFetch() async throws {
        let uuid = try await addUnsentItem(title: "Milk")
        let attempts = server.added.count

        server.isOffline = false
        await shopping.fetchItems()
        await wait { !server.rows.isEmpty }
        await settle()
        await shopping.fetchItems()
        await settle()

        #expect(server.titles == ["Milk"])
        #expect(server.added.count == attempts + 1)
        #expect(server.added.last?.title == "Milk")
        #expect(shopping.items.map(\.id) == [100])
        #expect(shopping.items.first?.title == "Milk")
        #expect(shopping.items.first?.uuid == uuid)
    }

    @Test func failedAddIsSentAgainOnceWhenNextEdited() async throws {
        let uuid = try await addUnsentItem(title: "Milk")

        server.isOffline = false
        shopping.updateItemByUUID(uuid: uuid, title: "Oat milk")
        shopping.updateItemByUUID(uuid: uuid, title: "Oat milk")
        await wait { !server.rows.isEmpty }
        await settle()

        #expect(server.titles == ["Oat milk"])
        #expect(server.added.last?.title == "Oat milk")
        #expect(shopping.items.map(\.id) == [100])
    }

    @Test func unsentItemSurvivesAFetch() async throws {
        let uuid = try await addUnsentItem(title: "Milk")

        await shopping.fetchItems { [] }

        #expect(shopping.items.map(\.uuid) == [uuid])
        #expect(shopping.items.first?.title == "Milk")
    }

    @Test func deletedUnsentItemIsNeverSent() async throws {
        let uuid = try await addUnsentItem(title: "Milk")

        server.isOffline = false
        shopping.deleteItemByUUID(uuid: uuid)
        await shopping.fetchItems()
        await settle()

        #expect(server.rows.isEmpty)
        #expect(server.deletedIds.isEmpty)
        #expect(shopping.items.isEmpty)
    }

    @Test func addWhoseReplyWasLostIsNotAddedTwice() async throws {
        let uuid = try await addUnsentItem(title: "Milk")
        server.isOffline = false
        server.losesReplies = true
        await shopping.fetchItems()
        await wait { !server.rows.isEmpty }
        await settle()

        server.losesReplies = false
        await shopping.fetchItems()
        await settle()

        #expect(server.titles == ["Milk"])
        #expect(shopping.items.map(\.id) == [100])
        #expect(shopping.items.first?.uuid == uuid)
    }

    @Test func newItemDoesNotShareAnIdWithASavedOne() async {
        server.isOffline = true
        shopping.items = [-1, -7].map {
            ShoppingItem(
                id: $0, title: "Milk", createdAt: Date(), updatedAt: Date(),
                source: .user, status: .created, storageLocation: nil, product: nil)
        }

        shopping.addItemWithoutStorageLocation()
        shopping.addItemWithoutStorageLocation()
        await settle()

        #expect(Set(shopping.items.map(\.id)).count == 4)
    }

    // MARK: Editing

    @Test func titleEditMovesUpdatedAtOnlyWhenTheTitleChanges() throws {
        let before = Date(timeIntervalSince1970: 1_800_000_000 - 1_000_000_000)
        shopping.items = [ShoppingItem(
            id: 100, title: "Milk", createdAt: before, updatedAt: before,
            source: .user, status: .created, storageLocation: nil, product: nil)]
        let uuid = try #require(shopping.items.first?.uuid)

        shopping.updateItemByUUID(uuid: uuid, title: "Milk")
        #expect(shopping.items.first?.updatedAt == before)

        shopping.updateItemByUUID(uuid: uuid, title: "Oat milk")
        #expect(try #require(shopping.items.first?.updatedAt) > before)
    }

    @Test func fetchThatChangesNothingKeepsTheRowBeingTyped() async throws {
        let before = Date().addingTimeInterval(-60)
        let now = Date()
        shopping.items = [savedItem(title: "Milk", updatedAt: before)]
        let uuid = try #require(shopping.items.first?.uuid)
        server.rows = [savedItem(title: "Milk", updatedAt: now)]

        await shopping.fetchItems()

        #expect(shopping.items.map(\.uuid) == [uuid])
        #expect(shopping.items.first?.updatedAt == now)
    }

    @Test func newerNameFromTheServerReplacesTheRow() async throws {
        shopping.items = [savedItem(title: "Milk", updatedAt: Date().addingTimeInterval(-60))]
        let uuid = try #require(shopping.items.first?.uuid)
        server.rows = [savedItem(title: "Oat milk", updatedAt: Date())]

        await shopping.fetchItems()

        #expect(shopping.items.map(\.title) == ["Oat milk"])
        // A row only reads its name when it's first drawn, so it needs a new `uuid` to show this one.
        #expect(shopping.items.first?.uuid != uuid)
    }

    private func savedItem(title: String, updatedAt: Date) -> ShoppingItem {
        ShoppingItem(
            id: 100, title: title, createdAt: updatedAt, updatedAt: updatedAt,
            source: .user, status: .created, storageLocation: nil, product: nil)
    }
}
