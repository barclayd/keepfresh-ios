import Extensions
import Foundation
import Models
import Testing
@testable import WatchKitchen

@MainActor
@Suite("Kitchen store")
struct KitchenStoreTests {
    private let file = KitchenFile(folder: .temporaryDirectory.appending(path: UUID().uuidString))

    private func store(
        _ server: FakeServer,
        patience: TimeInterval = 60 * 60,
        didSend: @escaping @MainActor () -> Void = {}) -> KitchenStore
    {
        KitchenStore(api: server, file: file, patience: patience, didSend: didSend)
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

    @Test("Moves an item, and gives it the longer date")
    func movesAnItemAndGivesItTheLongerDate() async throws {
        let bread = InventoryItem.sample(1, "Bread", days: 1, place: .pantry)
        let server = FakeServer(inventory: [bread])
        let store = store(server)
        await store.refresh()

        let longer = try #require(Calendar.current.date(byAdding: .day, value: 60, to: .now))
        store.move(bread, to: .freezer, expiryDate: longer)
        #expect(store.kitchen.inventory.first?.storageLocation == .freezer)
        #expect(store.kitchen.inventory.first?.expiryDate == longer)
        await store.refresh()

        #expect(server[\.updates].map(\.id) == [1])
        #expect(server[\.updates].first?.request.storageLocation == .freezer)
        #expect(server[\.updates].first?.request.expiryDate == longer)
        #expect(server[\.updates].first?.request.status == nil)
    }

    @Test("A move counts the days an item has already been here")
    func aMoveCountsTheDaysAnItemHasAlreadyBeenHere() throws {
        let bread = InventoryItem.sample(1, "Bread", days: 1, place: .pantry)
        var kitchen = Kitchen()
        #expect(kitchen.expiryDate(moving: bread, to: .freezer) == nil)

        kitchen.shelfLives[bread.product.category.id] = try JSONDecoder().decode(InventorySuggestionsResponse.self, from: Data("""
        {
            "shelfLifeInDays": {
                "opened": { "pantry": 2, "fridge": 3, "freezer": 60 },
                "unopened": { "pantry": 5, "fridge": 1, "freezer": 90 }
            },
            "expiryType": "Use By",
            "recommendedStorageLocation": "Pantry"
        }
        """.utf8))

        // Added yesterday, so 89 of its 90 days in the freezer are left, and none of its 1 day in the fridge.
        let frozen = try #require(kitchen.expiryDate(moving: bread, to: .freezer))
        #expect(frozen.time(.until).totalDays == 89)
        #expect(kitchen.expiryDate(moving: bread, to: .fridge) == nil)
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

    @Test("Cancelling a shop puts the basket back on the list")
    func cancellingAShopPutsTheBasketBackOnTheList() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread"), .sample(3, "Peas")])
        let store = store(server)
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])
        file.addTick(id: 2)
        store.cancelShop()
        await store.refresh()

        #expect(store.kitchen.leftToBuy.map(\.id) == [1, 2, 3])
        #expect(store.kitchen.shopStartedAt == nil)
        #expect(store.kitchen.shopping.allSatisfy { $0.expiryDate == nil })
        #expect(file.load().basket.isEmpty)
        #expect(server[\.sessions].isEmpty)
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

    // MARK: Requests that go wrong

    @Test("An add that worked but answered with an error isn't sent twice")
    func anAddThatWorkedButAnsweredWithAnErrorIsntSentTwice() async {
        let server = FakeServer()
        let store = store(server)
        await store.refresh()

        server[\.problems] = [.add: .breaksAfterwards]
        store.add(.sample(7, "Milk"), to: .fridge)
        store.setInBasket(true, store.kitchen.shopping[0])
        await store.refresh()

        server[\.problems] = [:]
        await store.refresh()
        #expect(server[\.shopping].map(\.id) == [101])
        #expect(store.kitchen.basket.map(\.id) == [101])
        #expect(store.kitchen.shopping.count == 1)
    }

    @Test("Adding the same thing twice on purpose adds two")
    func addingTheSameThingTwiceOnPurposeAddsTwo() async {
        let server = FakeServer()
        let store = store(server)
        server[\.connection] = .offline
        store.add(title: "Candles")
        store.add(title: "Candles")
        await store.refresh()

        server[\.connection] = .working
        await store.refresh()
        #expect(server[\.shopping].map(\.id) == [101, 102])
        #expect(store.kitchen.shopping.map(\.id) == [101, 102])
    }

    @Test("A shop waits if the watch can't tell whether it went through")
    func aShopWaitsIfTheWatchCantTellWhetherItWentThrough() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()
        store.setInBasket(true, store.kitchen.shopping[0])
        server[\.connection] = .offline
        store.finishShop()
        await store.refresh()

        server[\.connection] = .working
        server[\.problems] = [.list: .garbles]
        await store.refresh()
        #expect(server[\.sessions].isEmpty)
        #expect(store.kitchen.hasUnsentShop)

        server[\.problems] = [:]
        await store.refresh()
        #expect(server[\.sessions] == [[1]])
        #expect(!store.wasChangeRefused)
    }

    @Test("One change the server keeps failing on doesn't hold up the rest for ever")
    func oneChangeTheServerKeepsFailingOnDoesntHoldUpTheRestForEver() async {
        let milk = InventoryItem.sample(1, "Milk")
        let server = FakeServer(inventory: [milk])
        let store = store(server, patience: 0)
        await store.refresh()
        server[\.problems] = [.updateInventory: .breaks]
        store.finish(milk, wastePercentage: 25)
        store.add(title: "Kitchen roll")

        await store.refresh()
        await store.refresh()
        #expect(!store.wasChangeRefused)
        #expect(store.kitchen.inventory.isEmpty)
        #expect(server[\.shopping].isEmpty)

        await store.refresh()
        #expect(store.wasChangeRefused)
        #expect(store.kitchen.inventory.map(\.id) == [1])
        #expect(server[\.shopping].map(\.title) == ["Kitchen roll"])
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("A short outage doesn't lose a change, and other news still arrives")
    func aShortOutageDoesntLoseAChangeAndOtherNewsStillArrives() async {
        let milk = InventoryItem.sample(1, "Milk")
        let server = FakeServer(inventory: [milk])
        let store = store(server)
        await store.refresh()
        server[\.problems] = [.updateInventory: .breaks]
        store.finish(milk, wastePercentage: 25)
        server[\.inventory].append(.sample(2, "Peas"))
        for _ in 1...5 {
            await store.refresh()
        }

        #expect(!store.wasChangeRefused)
        #expect(store.kitchen.outbox.count == 1)
        #expect(store.kitchen.inventory.map(\.id) == [2])
    }

    @Test("A shop still goes through without something the server refused")
    func aShopStillGoesThroughWithoutSomethingTheServerRefused() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()
        server[\.connection] = .offline
        store.add(title: "Kitchen roll")
        for item in store.kitchen.shopping {
            store.setInBasket(true, item)
        }
        store.finishShop()

        server[\.connection] = .working
        server[\.problems] = [.add: .refuses]
        await store.refresh()
        #expect(store.wasChangeRefused)
        #expect(server[\.sessions] == [[1]])
        #expect(store.kitchen.shopping.isEmpty)
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("Finishing something the server refuses doesn't leave it on the list")
    func finishingSomethingTheServerRefusesDoesntLeaveItOnTheList() async {
        let milk = InventoryItem.sample(1, "Milk")
        let server = FakeServer(inventory: [milk])
        let store = store(server)
        await store.refresh()

        server[\.problems] = [.updateInventory: .refuses]
        store.finish(milk, wastePercentage: 0)
        #expect(store.kitchen.shopping.count == 1)
        await store.refresh()

        #expect(store.wasChangeRefused)
        #expect(server[\.shopping].isEmpty)
        #expect(store.kitchen.shopping.isEmpty)
        #expect(store.kitchen.inventory.map(\.id) == [1])
    }

    @Test("Removing something that has already gone isn't a problem")
    func removingSomethingThatHasAlreadyGoneIsntAProblem() async {
        let server = FakeServer(shopping: [.sample(1, "Milk")])
        let store = store(server)
        await store.refresh()

        server[\.shopping] = []
        server[\.problems] = [.delete: .refuses]
        store.removeFromList(store.kitchen.shopping[0])
        await store.refresh()
        #expect(!store.wasChangeRefused)
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("A screen can still find an item once the server gives it an id")
    func aScreenCanStillFindAnItemOnceTheServerGivesItAnID() async throws {
        let server = FakeServer()
        let store = store(server)
        server[\.connection] = .offline
        store.add(title: "Kitchen roll")
        let id = try #require(store.kitchen.shopping.first?.id)

        server[\.connection] = .working
        await store.refresh()
        #expect(store.kitchen.shoppingItem(id: id)?.id == 101)

        try store.setInBasket(true, #require(store.kitchen.shoppingItem(id: id)))
        #expect(store.kitchen.basket.map(\.id) == [101])
    }

    // MARK: Widgets and the saved kitchen

    @Test("Something ticked off in a widget reaches the basket")
    func somethingTickedOffInAWidgetReachesTheBasket() async {
        let server = FakeServer(shopping: [.sample(1, "Milk"), .sample(2, "Bread")])
        let store = store(server)
        await store.refresh()

        file.addTick(id: 1)
        #expect(file.load().basket.map(\.id) == [1])

        // A change in the app saves the kitchen, which mustn't undo the tick.
        store.add(title: "Kitchen roll")
        #expect(store.kitchen.basket.map(\.id) == [1])
        #expect(file.ticks().isEmpty)

        file.addTick(id: 2)
        await store.refresh()
        #expect(file.load().basket.map(\.id) == [1, 2])
    }

    @Test("Taking something back out of the basket beats an earlier tick")
    func takingSomethingBackOutOfTheBasketBeatsAnEarlierTick() async {
        let store = store(FakeServer(shopping: [.sample(1, "Milk")]))
        await store.refresh()
        file.addTick(id: 1)
        store.setInBasket(false, store.kitchen.shopping[0])
        await store.refresh()

        #expect(store.kitchen.basket.isEmpty)
        #expect(file.load().basket.isEmpty)
    }

    @Test("A kitchen that can't be read yet isn't saved over")
    func aKitchenThatCantBeReadYetIsntSavedOver() async throws {
        let milk = InventoryItem.sample(1, "Milk")
        let server = FakeServer(inventory: [milk])
        let first = store(server)
        await first.refresh()
        server[\.connection] = .offline
        first.finish(milk, wastePercentage: 25)
        await first.refresh()

        let path = file.folder.appending(path: "watch-kitchen.json").path()
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        server[\.connection] = .working
        let second = store(server)
        await second.refresh()
        #expect(server[\.updates].isEmpty)

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        await second.refresh()
        #expect(server[\.updates].map(\.id) == [1])
    }

    @Test("A change this version can't read doesn't take the others with it")
    func aChangeThisVersionCantReadDoesntTakeTheOthersWithIt() async throws {
        let server = FakeServer(inventory: [.sample(1, "Milk"), .sample(2, "Peas")])
        let first = store(server)
        await first.refresh()
        server[\.connection] = .offline
        for item in first.kitchen.inventory {
            first.finish(item, wastePercentage: 25)
        }
        await first.refresh()

        let url = file.folder.appending(path: "watch-kitchen.json")
        var saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var outbox = try #require(saved["outbox"] as? [[String: Any]])
        try #require(outbox.count == 2)
        outbox[0]["action"] = ["fromTheFuture": [:] as [String: Any]]
        saved["outbox"] = outbox
        try JSONSerialization.data(withJSONObject: saved).write(to: url)

        server[\.connection] = .working
        await store(server).refresh()
        #expect(server[\.updates].count == 1)
    }

    // MARK: Adding to the kitchen

    @Test("Food added to the kitchen shows at once, then gets its prediction from what was eaten before")
    func foodAddedToTheKitchenGetsItsPrediction() async throws {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        server[\.preview] = try .sample(usage: 72.4)
        let store = store(server)
        await store.refresh()

        let milk = Product.sample(7, "Milk")
        store.addToKitchen(milk, in: .fridge, expiryDate: .now)
        let shown = try #require(store.kitchen.inventory.first { $0.product.id == 7 })
        #expect(shown.id < 0)
        #expect(shown.predictedUse == nil)
        #expect(store.kitchen.recent.first == milk)

        await store.refresh()
        #expect(server[\.added].map(\.productId) == [7])
        #expect(server[\.added].first?.item.consumptionPrediction == 72)
        #expect(store.kitchen.inventory.count == 2)
        #expect(store.kitchen.item(shown.id)?.id == 101)
        #expect(store.kitchen.item(shown.id)?.predictedUse == 72)
    }

    @Test("Food added without a signal can be moved and finished before it's sent")
    func foodAddedWithoutASignalCanBeMovedAndFinished() async throws {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        store.addToKitchen(.sample(7, "Milk"), in: .fridge, expiryDate: .now)
        let milk = try #require(store.kitchen.inventory.first { $0.product.id == 7 })
        store.move(milk, to: .freezer)
        await store.refresh()
        #expect(store.kitchen.item(milk.id)?.storageLocation == .freezer)

        server[\.connection] = .working
        store.finish(milk, wastePercentage: 0)
        await store.refresh()
        #expect(server[\.added].count == 1)
        #expect(server[\.updates].map(\.id) == [101, 101])
        #expect(server[\.updates].first?.request.storageLocation == .freezer)
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("A lost reply doesn't add food to the kitchen twice")
    func aLostReplyDoesntAddFoodTwice() async {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        let store = store(server)
        await store.refresh()

        server[\.problems] = [.addInventory: .breaksAfterwards]
        store.addToKitchen(.sample(7, "Milk"), in: .fridge, expiryDate: .now)
        await store.refresh()

        server[\.problems] = [:]
        await store.refresh()
        #expect(server[\.added].count == 1)
        #expect(store.kitchen.inventory.map(\.product.id).sorted() == [1, 7])
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("Food the server refuses goes, along with what was done to it")
    func foodTheServerRefusesGoes() async throws {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        let store = store(server)
        await store.refresh()

        server[\.connection] = .offline
        store.addToKitchen(.sample(7, "Milk"), in: .fridge, expiryDate: .now)
        try store.open(#require(store.kitchen.inventory.first { $0.product.id == 7 }))
        await store.refresh()

        server[\.connection] = .working
        server[\.problems] = [.addInventory: .refuses]
        await store.refresh()
        #expect(store.kitchen.inventory.map(\.id) == [1])
        #expect(server[\.updates].isEmpty)
        #expect(store.kitchen.outbox.isEmpty)
    }

    @Test("A move that hasn't been sent survives fetching the kitchen again")
    func aMoveSurvivesFetchingTheKitchenAgain() async throws {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        let store = store(server)
        await store.refresh()

        server[\.problems] = [.updateInventory: .breaks]
        try store.move(#require(store.kitchen.item(1)), to: .freezer)
        await store.refresh()
        #expect(store.kitchen.item(1)?.storageLocation == .freezer)
    }

    // MARK: Recent items

    @Test("Goes back through what was bought to have enough to browse, newest first and each food once")
    func goesBackThroughWhatWasBought() async {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        server[\.history] = (0 ..< 24).map { index in
            .sample(
                500 + index,
                "Food \(index)",
                productID: index == 23 ? 10 : 10 + index,
                place: .pantry,
                updatedAt: .now.addingTimeInterval(-Double(index) * 3600))
        }
        let store = store(server)
        await store.refresh()
        #expect(store.kitchen.recent.map(\.id) == Array(10 ..< 33))
        #expect(store.kitchen.usualPlace(for: .sample(20, "Food 10")) == .pantry)
    }

    @Test("Older food doesn't push out what was added on the watch")
    func olderFoodDoesntPushOutWhatWasAdded() async {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        server[\.history] = (0 ..< 50).map { index in
            .sample(500 + index, "Food \(index)", productID: 10 + index, updatedAt: .now.addingTimeInterval(-Double(index) * 3600))
        }
        server[\.problems] = [.history: .breaks]
        let store = store(server)
        await store.refresh()
        store.addToKitchen(.sample(7, "Milk"), in: .fridge, expiryDate: .now)

        server[\.problems] = [:]
        await store.refresh()
        #expect(store.kitchen.recent.count == Kitchen.recentLimit)
        #expect(store.kitchen.recent.contains { $0.id == 7 })
    }

    @Test("Knows how long recent food keeps, and where it would keep for longer")
    func knowsHowLongRecentFoodKeeps() async throws {
        let server = FakeServer(inventory: [.sample(1, "Peas")])
        server[\.preview] = try .sample(usage: 80)
        server[\.history] = [.sample(500, "Milk", productID: 7)]
        let store = store(server)
        await store.refresh()

        let date = try #require(store.kitchen.expiryDate(adding: .sample(7, "Milk"), to: .fridge))
        #expect(Calendar.current.dateComponents([.day], from: .now, to: date.addingTimeInterval(60)).day == 7)
        #expect(store.kitchen.expiryDate(adding: .sample(7, "Milk"), to: .pantry) == nil)
        #expect(try store.kitchen.longerLastingPlace(for: #require(store.kitchen.item(1))) == .freezer)
    }
}
