import Foundation
import Models
import Testing
@testable import WatchKitchen

@MainActor
@Suite("Kitchen store")
struct KitchenStoreTests {
    private let file = KitchenFile(folder: .temporaryDirectory.appending(path: UUID().uuidString))

    private func store(_ server: FakeServer, didSend: @escaping @MainActor () -> Void = {}) -> KitchenStore {
        KitchenStore(api: server, file: file, didSend: didSend)
    }

    @Test("Shows what the server has, soonest first")
    func showsWhatTheServerHasSoonestFirst() async {
        let store = store(FakeServer(inventory: [.sample(1, "Peas", days: 90), .sample(2, "Milk", days: 1)]))
        await store.refresh()

        #expect(store.status == .ready)
        #expect(store.kitchen.inventory.map(\.id) == [2, 1])
    }

    @Test("Keeps the last kitchen when the phone is out of reach")
    func keepsTheLastKitchenWhenThePhoneIsOutOfReach() async {
        let server = FakeServer(inventory: [.sample(1, "Milk")])
        await store(server).refresh()
        server[\.connection] = .noPhone

        let reopened = store(server)
        await reopened.refresh()
        #expect(reopened.status == .needsPhone)
        #expect(reopened.kitchen.inventory.map(\.id) == [1])
    }

    @Test("Finishes an item offline, then tells the server once")
    func finishesAnItemOfflineThenTellsTheServerOnce() async {
        let milk = InventoryItem.sample(1, "Milk")
        let server = FakeServer(inventory: [milk])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        store.finish(milk, wastePercentage: 25)
        #expect(store.kitchen.inventory.isEmpty)
        await store.refresh()
        #expect(store.status == .offline)
        #expect(server[\.updates].isEmpty)

        // Still gone after the app is closed and opened again.
        let reopened = self.store(server)
        #expect(reopened.kitchen.inventory.isEmpty)
        server[\.connection] = .working
        await reopened.refresh()

        #expect(server[\.updates].map(\.id) == [1])
        #expect(server[\.updates].first?.request.status == .discarded)
        #expect(reopened.kitchen.outbox.isEmpty)
    }

    @Test("A change made mid-refresh isn't undone by it")
    func aChangeMadeMidRefreshIsntUndoneByIt() async {
        let milk = InventoryItem.sample(1, "Milk")
        let store = store(FakeServer(inventory: [milk]))
        await store.refresh()
        store.finish(milk, wastePercentage: 10)

        #expect(store.kitchen.inventory.isEmpty)
        #expect(!store.kitchen.outbox.isEmpty)
    }

    @Test("The basket survives a refresh")
    func theBasketSurvivesARefresh() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread", place: .pantry)])
        let store = store(server)
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])
        await store.refresh()

        #expect(store.kitchen.basket.map(\.id) == [1])
        #expect(store.kitchen.leftToBuy.map(\.id) == [2])
    }

    @Test("Walks the shop pantry, fridge, freezer, then the rest")
    func walksTheShopPantryFridgeFreezerThenTheRest() async {
        let store = store(FakeServer(shopping: [
            .sample(1, "Kitchen roll", place: nil, isProduct: false),
            .sample(2, "Peas", place: .freezer),
            .sample(3, "Milk", place: .fridge),
            .sample(4, "Bread", place: .pantry),
        ]))
        await store.refresh()
        #expect(store.kitchen.shoppingRoute.map(\.id) == [4, 3, 2, 1])
    }

    @Test("Finishing a shop only takes what is in the basket")
    func finishingAShopOnlyTakesWhatIsInTheBasket() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread")])
        var timesSent = 0
        let store = store(server) { timesSent += 1 }
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])
        store.finishShop()
        #expect(store.kitchen.shopping.map(\.id) == [2])
        await store.refresh()

        #expect(server[\.sessions] == [[1]])
        #expect(store.kitchen.inventory.map(\.id) == [1001])
        #expect(store.kitchen.shopping.map(\.id) == [2])
        #expect(timesSent == 1)
    }

    @Test("A lost reply doesn't buy everything twice")
    func aLostReplyDoesntBuyEverythingTwice() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])

        server[\.connection] = .dropsReplies
        store.finishShop()
        await store.refresh()
        server[\.connection] = .working
        await store.refresh()

        #expect(server[\.sessions] == [[1]])
        #expect(store.kitchen.inventory.map(\.id) == [1001])
    }

    @Test("A lost reply doesn't add to the list twice")
    func aLostReplyDoesntAddToTheListTwice() async {
        let server = FakeServer()
        let store = store(server)
        server[\.connection] = .dropsReplies
        store.add(title: "Kitchen roll")
        await store.refresh()
        server[\.connection] = .working
        await store.refresh()

        #expect(server[\.shopping].count == 1)
        #expect(store.kitchen.shopping.map(\.id) == server[\.shopping].map(\.id))
    }

    @Test("Something added offline can be bought before it is sent")
    func somethingAddedOfflineCanBeBoughtBeforeItIsSent() async {
        let server = FakeServer()
        let store = store(server)
        server[\.connection] = .offline
        store.add(.sample(7, "Milk"), to: .fridge)
        store.setInBasket(true, store.kitchen.shopping[0])
        store.finishShop()
        await store.refresh()

        server[\.connection] = .working
        await store.refresh()
        #expect(server[\.sessions] == [[101]])
        #expect(store.kitchen.shopping.isEmpty)
        #expect(store.kitchen.inventory.count == 1)
    }

    @Test("A refused change is dropped and put right")
    func aRefusedChangeIsDroppedAndPutRight() async {
        let milk = InventoryItem.sample(1, "Milk")
        let server = FakeServer(inventory: [milk])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .refuses
        store.finish(milk, wastePercentage: 0)
        await store.refresh()
        #expect(store.wasChangeRefused)

        server[\.connection] = .working
        await store.refresh()
        #expect(store.kitchen.inventory.map(\.id) == [1])
        #expect(store.kitchen.outbox.isEmpty)
    }
}
