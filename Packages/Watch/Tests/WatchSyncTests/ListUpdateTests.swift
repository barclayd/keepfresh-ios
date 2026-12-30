import Foundation
import Models
import Testing
@testable import WatchSync

@Suite("Telling the watch about the list")
struct ListUpdateTests {
    // MARK: Messages

    @Test("An update reads back the same from its message")
    func roundTrip() throws {
        let update = ListUpdate(items: [item(1, "Milk"), item(2, "Bread")], removed: [3])

        let message = try #require(update.message)
        let copy = try #require(ListUpdate(message))

        #expect(copy.sentAt == update.sentAt)
        #expect(copy.items.map(\.id) == [1, 2])
        #expect(copy.items.map(\.title) == ["Milk", "Bread"])
        #expect(copy.removed == [3])
    }

    @Test("A message of another kind isn't an update")
    func otherMessages() {
        #expect(ListUpdate([:]) == nil)
        #expect(ListUpdate(["kitchenChanged": true]) == nil)
        #expect(ListUpdate([ListUpdate.key: Data("nonsense".utf8)]) == nil)
    }

    // MARK: What to send

    @Test("Only items that are saved and named are sent")
    func readyItems() {
        var sent = SentList()

        let update = sent.update(to: [item(1, "Milk"), item(-2, "Bread"), item(3, " "), item(4, nil)])

        #expect(update?.items.map(\.id) == [1])
        #expect(update?.removed == [])
    }

    @Test("Nothing is sent when the watch would show the same")
    func nothingNew() {
        var sent = SentList()
        #expect(sent.update(to: []) == nil)
        #expect(sent.update(to: [item(1, "Milk")]) != nil)

        #expect(sent.update(to: [item(1, "Milk", status: .pendingCompletion)]) == nil)
        #expect(sent.update(to: [item(1, "Milk"), item(-2, "Bread")]) == nil)
        #expect(sent.update(to: [item(1, "Oat milk")]) != nil)
    }

    @Test("Something saved is sent even if the list is the same")
    func updateAnyway() {
        var sent = SentList()
        let first = sent.update(to: [item(1, "Milk")])

        let second = sent.updateAnyway(to: [item(1, "Milk")])

        #expect(second.items.map(\.id) == [1])
        #expect(second.sentAt >= first?.sentAt ?? .distantFuture)
    }

    @Test("What's gone from the list is sent as removed until it comes back")
    func removedItems() {
        var sent = SentList()
        _ = sent.update(to: [item(1, "Milk"), item(2, "Bread"), item(3, "Eggs")])

        #expect(sent.update(to: [item(1, "Milk"), item(3, "Eggs")])?.removed == [2])
        #expect(sent.update(to: [item(1, "Milk")])?.removed == [2, 3])
        #expect(sent.update(to: [item(1, "Milk"), item(2, "Bread")])?.removed == [3])
    }

    @Test("An item that loses its name isn't removed")
    func unnamedItem() {
        var sent = SentList()
        _ = sent.update(to: [item(1, "Milk"), item(2, "Bread")])

        let update = sent.update(to: [item(1, "Milk"), item(2, "")])

        #expect(update?.items.map(\.id) == [1])
        #expect(update?.removed == [])
    }

    @Test("Only the last 50 removed are remembered")
    func removedLimit() {
        var sent = SentList()
        _ = sent.update(to: (1...60).map { item($0, "Milk") })

        #expect(sent.update(to: [])?.removed == Array(11...60))
    }

    private func item(_ id: Int, _ title: String?, status: ShoppingItemStatus = .created) -> ShoppingItem {
        ShoppingItem(
            id: id,
            title: title,
            createdAt: .now,
            updatedAt: .now,
            source: .user,
            status: status,
            storageLocation: .fridge,
            product: nil)
    }
}
