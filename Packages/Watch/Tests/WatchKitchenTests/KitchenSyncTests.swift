import Extensions
import Foundation
import Models
import Testing
@testable import WatchKitchen
import WatchSync

/// Changes made on the iPhone and the watch at the same time.
@MainActor
@Suite("Kitchen sync")
struct KitchenSyncTests {
    private let file = KitchenFile(folder: .temporaryDirectory.appending(path: UUID().uuidString))

    private func store(_ server: FakeServer) -> KitchenStore {
        KitchenStore(api: server, file: file)
    }

    private var later: Date { .now.addingTimeInterval(60) }
    private var earlier: Date { .now.addingTimeInterval(-60) }

    // MARK: Fetching

    @Test("Asking for a refresh during one fetches again")
    func refreshDuringARefresh() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        server[\.duringList] = {
            server[\.shopping].append(.sample(2, "Bin bags", place: nil, isProduct: false))
            Task { @MainActor in await store.refresh() }
            try? await Task.sleep(for: .milliseconds(50))
        }

        await store.refresh()

        #expect(store.kitchen.shopping.map(\.id) == [1, 2])
    }

    @Test("Widgets are only redrawn when a fetch brings something new")
    func redrawsOnlyForChanges() async {
        let server = FakeServer(inventory: [.sample(1, "Milk")], shopping: [.sample(2, "Bread")])
        var redraws = 0
        let store = KitchenStore(api: server, file: file, didSave: { redraws += 1 })
        await store.refresh()
        let redrawsAtFirst = redraws

        await store.catchUp()
        await store.catchUp()
        #expect(redraws == redrawsAtFirst)

        server[\.shopping].append(.sample(3, "Bin bags", place: nil, isProduct: false))
        await store.catchUp()
        #expect(redraws == redrawsAtFirst + 1)
    }

    @Test("The shopping list still updates when the kitchen can't be fetched")
    func shoppingWithoutInventory() async {
        let server = FakeServer(inventory: [.sample(1, "Milk")], shopping: [.sample(2, "Bread")])
        let store = store(server)
        await store.refresh()

        server[\.problems] = [.inventory: .breaks]
        server[\.shopping].append(.sample(3, "Bin bags", place: nil, isProduct: false))
        await store.refresh()

        #expect(store.kitchen.shopping.map(\.id) == [2, 3])
        #expect(store.kitchen.inventory.map(\.id) == [1])
        #expect(store.status == .failed)
    }

    @Test("The kitchen still updates when the shopping list can't be fetched")
    func inventoryWithoutShopping() async {
        let server = FakeServer(inventory: [.sample(1, "Milk")], shopping: [.sample(2, "Bread")])
        let store = store(server)
        await store.refresh()

        server[\.problems] = [.list: .breaks]
        server[\.inventory].append(.sample(3, "Eggs"))
        await store.refresh()

        #expect(Set(store.kitchen.inventory.map(\.id)) == [1, 3])
        #expect(store.kitchen.shopping.map(\.id) == [2])
    }

    @Test("Something the iPhone hasn't named yet stays off the list")
    func unnamedItems() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "", place: nil, isProduct: false)])
        let store = store(server)
        await store.refresh()
        #expect(store.kitchen.shopping.map(\.id) == [1])

        server[\.shopping][1] = .sample(2, "Bin bags", place: nil, isProduct: false)
        await store.refresh()
        #expect(store.kitchen.shopping.map(\.id) == [1, 2])
    }

    // MARK: Last change wins

    @Test("Something removed offline stays if the iPhone changed it later")
    func olderRemovalLoses() async throws {
        let server = FakeServer(shopping: [.sample(1, "Milk", updatedAt: earlier)])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.removeFromList(#require(store.kitchen.shopping.first))
        await store.refresh()

        server[\.connection] = .working
        server[\.shopping] = [.sample(1, "Oat milk", updatedAt: later)]
        await store.refresh()

        #expect(server[\.shopping].map(\.id) == [1])
        #expect(store.kitchen.shopping.map(\.id) == [1])
        #expect(store.kitchen.outbox.isEmpty)
        #expect(!store.wasChangeRefused)
    }

    @Test("Something removed offline goes if the iPhone changed it earlier")
    func newerRemovalWins() async throws {
        let server = FakeServer(shopping: [.sample(1, "Milk", updatedAt: earlier)])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.removeFromList(#require(store.kitchen.shopping.first))
        await store.refresh()

        server[\.connection] = .working
        server[\.shopping] = [.sample(1, "Oat milk", updatedAt: earlier.addingTimeInterval(30))]
        await store.refresh()

        #expect(server[\.shopping].isEmpty)
        #expect(store.kitchen.shopping.isEmpty)
    }

    @Test("Food moved offline stays put if the iPhone changed it later")
    func olderMoveLoses() async throws {
        let server = FakeServer(inventory: [.sample(1, "Bread", updatedAt: earlier)])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.move(#require(store.kitchen.inventory.first), to: .freezer)
        await store.refresh()

        server[\.connection] = .working
        server[\.inventory] = [.sample(1, "Bread", place: .pantry, updatedAt: later)]
        await store.refresh()

        #expect(server[\.updates].isEmpty)
        #expect(store.kitchen.inventory.first?.storageLocation == .pantry)
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("Food finished on the iPhone isn't brought back by an offline change")
    func goneFoodStaysGone() async throws {
        let server = FakeServer(inventory: [.sample(1, "Bread", updatedAt: earlier)])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.move(#require(store.kitchen.inventory.first), to: .freezer)
        await store.refresh()

        server[\.connection] = .working
        server[\.inventory] = []
        await store.refresh()

        #expect(server[\.updates].isEmpty)
        #expect(store.kitchen.inventory.isEmpty)
        #expect(!store.wasChangeRefused)
    }

    // MARK: Merging offline changes

    @Test("Two offline changes to the same food are both sent")
    func twoChangesToOneItem() async throws {
        let server = FakeServer(inventory: [.sample(1, "Bread", updatedAt: earlier)])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.open(#require(store.kitchen.inventory.first))
        try store.move(#require(store.kitchen.inventory.first), to: .freezer)
        await store.refresh()

        server[\.connection] = .working
        await store.refresh()

        #expect(server[\.updates].map(\.id) == [1, 1])
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("Offline changes on both devices are all kept")
    func bothDevicesOffline() async throws {
        let server = FakeServer(shopping: [.sample(1, "Milk", updatedAt: earlier), .sample(2, "Bread", updatedAt: earlier)])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.removeFromList(#require(store.kitchen.shopping.first))
        store.add(title: "Foil")
        await store.refresh()

        // The iPhone gets there first.
        server[\.connection] = .working
        server[\.shopping].append(.sample(3, "Bin bags", place: nil, isProduct: false))
        await store.refresh()

        #expect(Set(server[\.shopping].compactMap { $0.product?.name ?? $0.title }) == ["Bread", "Bin bags", "Foil"])
        #expect(Set(store.kitchen.shopping.map(\.id)) == Set(server[\.shopping].map(\.id)))
    }

    @Test("The same thing added offline on both devices is only on the list once")
    func sameThingOnBoth() async {
        let server = FakeServer()
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        store.add(title: "Bin bags")
        await store.refresh()

        server[\.connection] = .working
        server[\.shopping] = [.sample(3, "Bin bags", place: nil, isProduct: false)]
        await store.refresh()

        #expect(server[\.shopping].map(\.id) == [3])
        #expect(store.kitchen.shopping.map(\.id) == [3])
    }

    @Test("A finished shop whose reply was lost leaves what's been added again since")
    func addedAgainAfterShop() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])

        server[\.connection] = .dropsReplies
        store.finishShop()
        await store.refresh()

        server[\.connection] = .working
        server[\.shopping] = [.sample(2, "Milk")]
        await store.refresh()

        #expect(server[\.sessions] == [[1]])
        #expect(server[\.shopping].map(\.id) == [2])
        #expect(store.kitchen.shopping.map(\.id) == [2])
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("Changes saved by an older version, without a date, are still sent")
    func changesWithoutADate() async throws {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread")])
        let older = store(server)
        await older.refresh()
        server[\.connection] = .offline
        try older.removeFromList(#require(older.kitchen.shopping.first))
        await older.refresh()

        let url = file.folder.appending(path: "watch-kitchen.json")
        var saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var outbox = try #require(saved["outbox"] as? [[String: Any]])
        for index in outbox.indices {
            #expect(outbox[index].removeValue(forKey: "madeAt") != nil)
        }
        saved["outbox"] = outbox
        try JSONSerialization.data(withJSONObject: saved).write(to: url)

        let store = store(server)
        #expect(store.kitchen.outbox.map(\.madeAt) == [nil])

        server[\.connection] = .working
        await store.refresh()

        #expect(server[\.shopping].map(\.id) == [2])
        #expect(store.kitchen.outbox.isEmpty)
    }

    // MARK: From the iPhone

    @Test("What the iPhone adds shows before the server answers")
    func updateShowsAtOnce() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()

        store.receive(ListUpdate(items: [.sample(1, "Milk"), .sample(2, "Bread")]))

        #expect(store.kitchen.shopping.map(\.id) == [1, 2])
    }

    @Test("An update makes the watch fetch from the server")
    func updateFetches() async throws {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()

        server[\.inventory] = [.sample(3, "Eggs")]
        store.receive(ListUpdate(items: [.sample(1, "Milk")]))
        try await eventually { !store.kitchen.inventory.isEmpty }

        #expect(store.kitchen.inventory.map(\.id) == [3])
    }

    @Test("An update older than the last one is ignored")
    func olderUpdateIsIgnored() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()

        store.receive(ListUpdate(sentAt: later, items: [.sample(1, "Milk"), .sample(2, "Bread")]))
        store.receive(ListUpdate(sentAt: later.addingTimeInterval(-30), items: [.sample(1, "Milk")], removed: [2]))

        #expect(store.kitchen.shopping.map(\.id) == [1, 2])
    }

    @Test("Something missing from an update stays unless it was removed")
    func onlyRemovedItemsGo() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread"), .sample(3, "Eggs")])
        let store = store(server)
        await store.refresh()

        store.receive(ListUpdate(items: [.sample(1, "Milk")], removed: [3]))

        #expect(store.kitchen.shopping.map(\.id) == [1, 2])
    }

    @Test("Something just removed on the watch isn't brought back by the iPhone")
    func removalWaitingToBeSent() async throws {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread")])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        try store.removeFromList(#require(store.kitchen.shopping.first))
        store.receive(ListUpdate(items: [.sample(1, "Milk"), .sample(2, "Bread")]))

        #expect(store.kitchen.shopping.map(\.id) == [2])
        #expect(store.kitchen.outbox.count == 1)
    }

    @Test("An update leaves the watch's basket alone")
    func updateKeepsTheBasket() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread")])
        let store = store(server)
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])

        store.receive(ListUpdate(items: [.sample(1, "Oat milk", updatedAt: later), .sample(2, "Bread")]))

        #expect(store.kitchen.basket.map(\.id) == [1])
        #expect(store.kitchen.basket.first?.product?.name == "Oat milk")
        #expect(store.kitchen.leftToBuy.map(\.id) == [2])
    }

    private func eventually(_ isTrue: () -> Bool) async throws {
        for _ in 0 ..< 100 where !isTrue() {
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
