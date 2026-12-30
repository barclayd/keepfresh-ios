import Extensions
import Foundation
import Models
import WatchSync

/// Everything the watch knows, saved as one file so the app and its widgets show the same thing.
public struct Kitchen: Codable, Sendable {
    /// What's in the kitchen, soonest to go off first.
    public internal(set) var inventory: [InventoryItem] = []
    public internal(set) var shopping: [ShoppingItem] = []
    /// Things finished or bought before, newest first, to add again to the list or the kitchen.
    public internal(set) var recent: [Product] = []
    /// Where each recent product was last kept, by product ID.
    var recentPlaces: [Int: StorageLocation] = [:]
    public internal(set) var shelfLives: [Int: InventorySuggestionsResponse] = [:]
    public internal(set) var shopStartedAt: Date?
    public internal(set) var refreshedAt: Date?

    var outbox: [PendingChange] = []
    var lastTemporaryID = 0
    /// The ids the server gave things added on this watch, by the placeholder ids that screens and
    /// widgets may still be holding.
    var realIDs: [Int: Int] = [:]

    static let recentLimit = 30

    public init() {}

    // MARK: Reading

    public var basket: [ShoppingItem] {
        shopping.filter(\.isInBasket)
    }

    public var leftToBuy: [ShoppingItem] {
        shopping.filter { !$0.isInBasket }
    }

    /// The order to walk round the shop: pantry, fridge, freezer, then everything else.
    public var shoppingRoute: [ShoppingItem] {
        StorageLocation.allCases.flatMap { place in shopping.filter { $0.storageLocation == place } }
            + shopping.filter { $0.storageLocation == nil }
    }

    /// The next thing to pick up, starting from `id` and wrapping round to anything skipped.
    public func nextToBuy(after id: ShoppingItem.ID? = nil) -> ShoppingItem? {
        let route = shoppingRoute
        guard let id = id.map(currentID), let index = route.firstIndex(where: { $0.id == id }) else {
            return route.first { !$0.isInBasket }
        }
        return (route[(index + 1)...] + route[..<index]).first { !$0.isInBasket }
    }

    /// Something in the kitchen, even if the server has given it its real id since `id` was read.
    public func item(_ id: InventoryItem.ID) -> InventoryItem? {
        let id = currentID(id)
        return inventory.first { $0.id == id }
    }

    public func items(in place: StorageLocation) -> [InventoryItem] {
        inventory.filter { $0.storageLocation == place }
    }

    public func shoppingItem(for product: Product) -> ShoppingItem? {
        shopping.first { $0.product?.id == product.id }
    }

    /// Something on the list, even if the server has given it its real id since `id` was read.
    public func shoppingItem(id: ShoppingItem.ID) -> ShoppingItem? {
        let id = currentID(id)
        return shopping.first { $0.id == id }
    }

    private func currentID(_ id: Int) -> Int {
        realIDs[id] ?? id
    }

    /// Whether anything is waiting for a connection.
    public var hasUnsentChanges: Bool {
        !outbox.isEmpty
    }

    /// Sent to the server once there is a connection.
    public var hasUnsentShop: Bool {
        outbox.contains(where: \.isFinishedShop)
    }

    /// When food bought today will go off. Matches the iPhone, which falls back to today.
    public func expiryDate(for item: ShoppingItem, now: Date = Date()) -> Date {
        if let date = item.expiryDate { return date }
        guard let place = item.storageLocation,
              let category = item.product?.category.id,
              let days = shelfLives[category]?.shelfLifeInDays[.unopened][place]
        else {
            return now
        }
        return Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
    }

    /// The sooner date to use once `item` is opened, if opening it makes a difference.
    public func expiryDateOnceOpened(_ item: InventoryItem, now: Date = Date()) -> Date? {
        guard item.status == .unopened,
              let shelfLife = shelfLives[item.product.category.id]?.shelfLifeInDays,
              let opened = shelfLife[.opened][item.storageLocation],
              let unopened = shelfLife[.unopened][item.storageLocation],
              opened < unopened
        else {
            return nil
        }
        let days = item.expiryDate.time(.until, from: now).totalDays - (unopened - opened)
        guard days > 0 else { return nil }
        return Calendar.current.date(byAdding: .day, value: days, to: now)
    }

    /// The date to use once `item` is kept in `place` instead, counting the days it has already been here.
    /// Nil leaves the date alone. The iPhone suggests the same one.
    public func expiryDate(moving item: InventoryItem, to place: StorageLocation, now: Date = Date()) -> Date? {
        let status: ProductSearchItemStatus = item.status == .opened ? .opened : .unopened
        guard let shelfLife = shelfLives[item.product.category.id]?.shelfLifeInDays[status][place] else { return nil }
        let days = shelfLife - item.createdAt.time(.since, from: now).totalDays
        guard days > 0 else { return nil }
        return Calendar.current.date(byAdding: .day, value: days, to: now)
    }

    /// When `product` will go off if it's put in `place` today, if we know how long that kind of food keeps.
    public func expiryDate(adding product: Product, to place: StorageLocation, now: Date = Date()) -> Date? {
        guard let days = shelfLives[product.category.id]?.shelfLifeInDays[.unopened][place] else { return nil }
        return Calendar.current.date(byAdding: .day, value: days, to: now)
    }

    /// Where `item` would keep for longer than it does now.
    public func longerLastingPlace(for item: InventoryItem) -> StorageLocation? {
        shelfLives[item.product.category.id]?.longerLastingLocation(than: item.storageLocation)
    }

    /// Where a product was last kept, or where that kind of food usually goes.
    public func usualPlace(for product: Product) -> StorageLocation? {
        recentPlaces[product.id] ?? shelfLives[product.category.id]?.recommendedStorageLocation
    }

    // MARK: Changing

    /// Ticks or unticks something in the shop. Nothing is sent until the shop is finished.
    mutating func setInBasket(_ isInBasket: Bool, id: ShoppingItem.ID, now: Date = Date()) {
        let id = currentID(id)
        guard let index = shopping.firstIndex(where: { $0.id == id }) else { return }
        if isInBasket {
            shopStartedAt = shopStartedAt ?? now
            shopping[index].expiryDate = shopping[index].storageLocation == nil
                ? nil
                : expiryDate(for: shopping[index], now: now)
            shopping[index].status = .pendingCompletion
        } else {
            shopping[index].status = .created
            shopping[index].expiryDate = nil
        }
        if basket.isEmpty { shopStartedAt = nil }
    }

    /// Puts anything ticked off from a widget in the basket.
    mutating func apply(_ ticks: [KitchenFile.Tick]) {
        for tick in ticks where shoppingItem(id: tick.id)?.isInBasket == false {
            setInBasket(true, id: tick.id, now: tick.date)
        }
    }

    /// Puts everything in the basket back on the list.
    mutating func cancelShop() {
        for item in basket {
            setInBasket(false, id: item.id)
        }
    }

    mutating func setExpiryDate(_ date: Date, shoppingID id: ShoppingItem.ID) {
        let id = currentID(id)
        guard let index = shopping.firstIndex(where: { $0.id == id }) else { return }
        shopping[index].expiryDate = date
    }

    mutating func open(_ id: InventoryItem.ID, expiryDate: Date?, now: Date = Date()) {
        let id = currentID(id)
        guard let index = inventory.firstIndex(where: { $0.id == id }) else { return }
        inventory[index].status = .opened
        inventory[index].openedAt = now
        if let expiryDate { inventory[index].expiryDate = expiryDate }
        sortInventory()
        outbox.append(PendingChange(.updateInventory(
            id: id,
            request: UpdateInventoryItemRequest(status: .opened, percentageRemaining: nil, expiryDate: expiryDate))))
    }

    mutating func move(_ id: InventoryItem.ID, to place: StorageLocation, expiryDate: Date?) {
        let id = currentID(id)
        guard let index = inventory.firstIndex(where: { $0.id == id }) else { return }
        inventory[index].storageLocation = place
        if let expiryDate { inventory[index].expiryDate = expiryDate }
        sortInventory()
        outbox.append(PendingChange(.updateInventory(
            id: id,
            request: UpdateInventoryItemRequest(storageLocation: place, percentageRemaining: nil, expiryDate: expiryDate))))
    }

    /// Puts something straight into the kitchen, without going through the list.
    mutating func addToKitchen(_ product: Product, in place: StorageLocation, expiryDate: Date, now: Date = Date()) {
        lastTemporaryID -= 1
        let expiryType = shelfLives[product.category.id]?.expiryType ?? product.category.expiryType
        inventory.append(InventoryItem(
            id: lastTemporaryID,
            createdAt: now,
            updatedAt: now,
            status: .unopened,
            storageLocation: place,
            consumptionPrediction: 100,
            consumptionPredictionChangedAt: nil,
            expiryDate: expiryDate,
            expiryType: expiryType,
            product: product))
        sortInventory()
        remember(product, keptIn: place)
        outbox.append(PendingChange(.addInventory(
            temporaryID: lastTemporaryID,
            categoryID: product.category.id,
            request: AddInventoryItemRequest(
                item: .init(
                    expiryDate: expiryDate,
                    storageLocation: place,
                    status: .unopened,
                    expiryType: expiryType,
                    consumptionPrediction: nil,
                    consumptionPredictionChangedAt: nil),
                productId: product.id,
                quantity: 1))))
    }

    /// Finishes an item. When nothing was wasted and it was the last of its kind, it goes back on
    /// the shopping list, as it does on the iPhone.
    mutating func finish(_ id: InventoryItem.ID, wastePercentage: Int, now: Date = Date()) {
        guard let item = item(id) else { return }
        let id = item.id
        inventory.removeAll { $0.id == id }
        let change = PendingChange(.updateInventory(
            id: id,
            request: UpdateInventoryItemRequest(
                status: wastePercentage == 0 ? .consumed : .discarded,
                percentageRemaining: Double(wastePercentage))))
        outbox.append(change)
        remember(item.product, keptIn: item.storageLocation)

        let hasMore = inventory.contains { $0.product.category.id == item.product.category.id }
        if wastePercentage == 0, !hasMore, shoppingItem(for: item.product) == nil {
            add(item.product, to: item.storageLocation, source: .ai, cause: change.id, now: now)
        }
    }

    mutating func add(
        _ product: Product,
        to place: StorageLocation?,
        source: ShoppingItemSource = .user,
        cause: PendingChange.ID? = nil,
        now: Date = Date())
    {
        appendToList(
            title: nil,
            product: product,
            request: AddShoppingItemRequest(
                title: nil,
                source: source,
                storageLocation: place,
                productId: product.id,
                quantity: 1),
            cause: cause,
            now: now)
    }

    /// Adds something typed or dictated, which KeepFresh ticks off but doesn't track in the kitchen.
    mutating func add(title: String, now: Date = Date()) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        appendToList(
            title: title,
            product: nil,
            request: AddShoppingItemRequest(title: title, source: .user, storageLocation: nil, productId: nil, quantity: nil),
            now: now)
    }

    mutating func removeFromList(_ id: ShoppingItem.ID) {
        let id = currentID(id)
        shopping.removeAll { $0.id == id }
        if id > 0 || outbox.contains(where: { $0.addsShoppingItem(id) && $0.listBefore != nil }) {
            outbox.append(PendingChange(.removeShopping(id: id)))
        } else {
            // Never left the watch, so there is nothing to undo.
            outbox.removeAll { $0.addsShoppingItem(id) }
        }
        if basket.isEmpty { shopStartedAt = nil }
    }

    /// Moves the basket into the kitchen.
    mutating func finishShop(now: Date = Date()) {
        let basket = basket
        guard !basket.isEmpty else { return }

        let food = basket.filter { $0.storageLocation != nil }
        if !food.isEmpty {
            outbox.append(PendingChange(.finishShop(CreateShoppingSessionRequest(
                createdAt: shopStartedAt ?? now,
                updatedAt: now,
                shoppingItems: food.map {
                    ShoppingSessionItem(shoppingItemId: $0.id, expiryDate: expiryDate(for: $0, now: now))
                }))))
        }
        for item in basket where item.storageLocation == nil {
            outbox.append(PendingChange(.completeShopping(id: item.id)))
        }
        for item in food {
            if let product = item.product { remember(product, keptIn: item.storageLocation) }
        }

        shopping.removeAll(where: \.isInBasket)
        shopStartedAt = nil
    }

    mutating func remember(_ product: Product, keptIn place: StorageLocation?) {
        if let place { recentPlaces[product.id] = place }
        recent.removeAll { $0.id == product.id }
        recent.insert(product, at: 0)
        recent = Array(recent.prefix(Self.recentLimit))
        recentPlaces = recentPlaces.filter { id, _ in recent.contains { $0.id == id } }
    }

    /// Adds food from further back behind what's already remembered.
    mutating func recall(_ product: Product, keptIn place: StorageLocation) {
        guard recent.count < Self.recentLimit, !recent.contains(where: { $0.id == product.id }) else { return }
        recent.append(product)
        recentPlaces[product.id] = place
    }

    private mutating func appendToList(
        title: String?,
        product: Product?,
        request: AddShoppingItemRequest,
        cause: PendingChange.ID? = nil,
        now: Date)
    {
        lastTemporaryID -= 1
        shopping.append(ShoppingItem(
            id: lastTemporaryID,
            title: title,
            createdAt: now,
            updatedAt: now,
            source: request.source,
            status: .created,
            storageLocation: request.storageLocation,
            product: product))
        outbox.append(PendingChange(.addShopping(temporaryID: lastTemporaryID, request: request), cause: cause))
    }

    // MARK: Merging with the server

    /// Everything but when it was fetched, to tell whether a fetch brought anything new.
    var contents: Data? {
        var copy = self
        copy.refreshedAt = refreshedAt.map { _ in .distantPast }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(copy)
    }

    /// Takes the server's word for everything except what the watch alone knows: the order of the
    /// list, what's in the basket, and changes still waiting to be sent.
    ///
    /// Keeps the watch's copy of anything that couldn't be fetched.
    mutating func merge(inventory serverInventory: [InventoryItem]?, shopping serverShopping: [ShoppingItem]?, now: Date = Date()) {
        if let serverInventory {
            let unsent = inventory.filter { local in outbox.contains { $0.addsInventoryItem(local.id) } }
            inventory = serverInventory.filter(\.isInKitchen) + unsent
        }
        if let serverShopping {
            var remaining = Dictionary(
                serverShopping.filter { $0.status != .completed && $0.hasName }.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first })
            var merged = shopping.compactMap { local -> ShoppingItem? in
                guard local.id > 0 else {
                    return outbox.contains { $0.addsShoppingItem(local.id) } ? local : nil
                }
                return remaining.removeValue(forKey: local.id)?.inBasket(of: local)
            }
            merged += serverShopping.compactMap { remaining.removeValue(forKey: $0.id)?.inBasket(of: nil) }
            shopping = merged
        }
        realIDs = realIDs.filter { _, id in shopping.contains { $0.id == id } || inventory.contains { $0.id == id } }

        for change in outbox {
            reapply(change)
        }
        sortInventory()
        if basket.isEmpty { shopStartedAt = nil }
        if serverInventory != nil, serverShopping != nil { refreshedAt = now }
    }

    /// Shows what the iPhone says is on the list, ahead of the server. False if the server has been asked since.
    mutating func show(_ update: ListUpdate) -> Bool {
        if let refreshedAt, update.sentAt <= refreshedAt { return false }

        let gone = Set(update.removed + update.items.filter { $0.status == .completed }.map(\.id))
        var remaining = Dictionary(
            update.items.filter { !gone.contains($0.id) && $0.hasName }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        shopping = shopping.compactMap { local in
            guard !gone.contains(local.id) else { return nil }
            guard let item = remaining.removeValue(forKey: local.id), item.updatedAt >= local.updatedAt else { return local }
            return item.inBasket(of: local)
        }
        // Anything older that isn't on the watch was taken off the list here, and the iPhone hasn't heard yet.
        let oldest = refreshedAt.map { $0.addingTimeInterval(-2) } ?? .distantPast
        shopping += update.items.compactMap { item in
            guard let item = remaining.removeValue(forKey: item.id), item.createdAt > oldest else { return nil }
            return item.inBasket(of: nil)
        }

        for change in outbox {
            reapply(change)
        }
        if basket.isEmpty { shopStartedAt = nil }
        return true
    }

    /// Drops changes that something newer on the server has overtaken, so the last change wins.
    /// Leaves out what couldn't be fetched, and changes made too recently to have been overtaken.
    /// True if there was anything to drop.
    mutating func settle(inventory: [InventoryItem]?, shopping: [ShoppingItem]?, now: Date = Date()) -> Bool {
        let before = outbox.count
        for id in outbox.map(\.id) {
            guard let change = outbox.first(where: { $0.id == id }), change.hasWaited(now: now) else { continue }
            switch change.target {
            case let .food(itemID):
                guard let inventory else { continue }
                if let item = inventory.first(where: { $0.id == itemID && $0.isInKitchen }) {
                    guard change.isOlder(than: item.updatedAt) else { continue }
                    if change.isRetry, change.matches(item) {
                        // It got there the first time round, which is what makes the server's copy newer.
                        outbox.removeAll { $0.id == id }
                        renew(.food(itemID))
                    } else {
                        drop(id)
                    }
                } else if change.isRetry {
                    // Most likely finished by this very change, so what follows from it still stands.
                    outbox.removeAll { $0.id == id }
                } else {
                    drop(id)
                }
            case let .listItem(itemID):
                guard let shopping else { continue }
                if let item = shopping.first(where: { $0.id == itemID }), !change.isOlder(than: item.updatedAt) { continue }
                drop(id)
            case nil:
                continue
            }
        }
        return outbox.count != before
    }

    /// Our own change has just made the server's copy newer. That mustn't count against the changes behind it.
    mutating func renew(_ target: PendingChange.Target, now: Date = Date()) {
        for index in outbox.indices where outbox[index].target == target && outbox[index].madeAt != nil {
            outbox[index].madeAt = now
        }
    }

    private mutating func reapply(_ change: PendingChange) {
        switch change.action {
        case let .updateInventory(id, request):
            guard let index = inventory.firstIndex(where: { $0.id == id }) else { return }
            if request.status == .consumed || request.status == .discarded {
                inventory.remove(at: index)
                return
            }
            if let status = request.status { inventory[index].status = status }
            if let place = request.storageLocation { inventory[index].storageLocation = place }
            if let expiryDate = request.expiryDate { inventory[index].expiryDate = expiryDate }
        case let .removeShopping(id), let .completeShopping(id):
            shopping.removeAll { $0.id == id }
        case let .finishShop(request):
            let bought = Set(request.shoppingItems.map(\.shoppingItemId))
            shopping.removeAll { bought.contains($0.id) }
        case .addInventory, .addShopping:
            break
        }
    }

    /// The server has given an item added on the watch its real id.
    mutating func confirmAdded(_ temporaryID: Int, as item: ShoppingItem) {
        for index in outbox.indices {
            outbox[index].replaceShoppingID(temporaryID, with: item.id)
        }
        renew(.listItem(item.id))
        realIDs[temporaryID] = item.id
        guard let index = shopping.firstIndex(where: { $0.id == temporaryID }) else { return }
        shopping[index].id = item.id

        // A refresh may have brought in the server's copy first. Keep whichever is in the basket.
        let copies = shopping.filter { $0.id == item.id }
        guard copies.count > 1, let copy = copies.first(where: \.isInBasket) ?? copies.first else { return }
        shopping[index] = copy
        let position = shopping[...index].count { $0.id != item.id }
        shopping.removeAll { $0.id == item.id }
        shopping.insert(copy, at: position)
    }

    /// The server has given food added on the watch its real id.
    mutating func confirmAddedToKitchen(_ temporaryID: Int, as id: InventoryItem.ID, prediction: Int?) {
        for index in outbox.indices {
            outbox[index].replaceInventoryID(temporaryID, with: id)
        }
        renew(.food(id))
        realIDs[temporaryID] = id
        guard let index = inventory.firstIndex(where: { $0.id == temporaryID }) else { return }
        if inventory.contains(where: { $0.id == id }) {
            // A refresh brought in the server's copy first.
            inventory.remove(at: index)
        } else {
            inventory[index] = inventory[index].confirmed(as: id, prediction: prediction)
        }
        sortInventory()
    }

    /// Gives up on a change, and on anything that only makes sense if it had worked.
    mutating func drop(_ id: PendingChange.ID) {
        guard let change = outbox.first(where: { $0.id == id }) else { return }
        outbox.removeAll { $0.id == id }

        if case let .addShopping(temporaryID, _) = change.action {
            shopping.removeAll { $0.id == temporaryID }
            outbox = outbox.compactMap { $0.without(shoppingID: temporaryID) }
            if basket.isEmpty { shopStartedAt = nil }
        }
        if case let .addInventory(temporaryID, _, _) = change.action {
            inventory.removeAll { $0.id == temporaryID }
            for update in outbox where update.updatesInventoryItem(temporaryID) {
                drop(update.id)
            }
        }
        for effect in outbox where effect.cause == id {
            drop(effect.id)
        }
    }

    mutating func addBought(_ items: [InventoryItem]) {
        let known = Set(inventory.map(\.id))
        inventory += items.filter { !known.contains($0.id) }
        sortInventory()
    }

    private mutating func sortInventory() {
        inventory.sort { ($0.expiryDate, $0.id) < ($1.expiryDate, $1.id) }
    }
}

extension Kitchen {
    /// Reads whatever it can. Food can be fetched again, but unsent changes can't, so an update that
    /// changes how one part is stored mustn't lose the rest.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<Value: Decodable>(_ key: CodingKeys) -> Value? {
            try? container.decodeIfPresent(Value.self, forKey: key)
        }

        let inventory: [InventoryItem]? = value(.inventory)
        let shopping: [ShoppingItem]? = value(.shopping)
        self.inventory = inventory ?? []
        self.shopping = shopping ?? []
        recent = value(.recent) ?? []
        recentPlaces = value(.recentPlaces) ?? [:]
        shelfLives = value(.shelfLives) ?? [:]
        shopStartedAt = value(.shopStartedAt)
        // Without these there is nothing to show until the next refresh.
        refreshedAt = inventory == nil || shopping == nil ? nil : value(.refreshedAt)

        let outbox: [Readable<PendingChange>]? = value(.outbox)
        self.outbox = (outbox ?? []).compactMap(\.value)
        lastTemporaryID = value(.lastTemporaryID) ?? 0
        realIDs = value(.realIDs) ?? [:]
    }

    /// Something in a list that is skipped, rather than losing the whole list, if it can't be read.
    private struct Readable<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: any Decoder) throws {
            value = try? Value(from: decoder)
        }
    }
}

public extension InventoryItem {
    /// How much of this is likely to be eaten, as a percentage. Nil until the server knows about it.
    var predictedUse: Int? {
        id > 0 ? consumptionPrediction : nil
    }

    internal func confirmed(as id: Int, prediction: Int?) -> InventoryItem {
        InventoryItem(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            openedAt: openedAt,
            status: status,
            storageLocation: storageLocation,
            consumptionPrediction: prediction ?? consumptionPrediction,
            consumptionPredictionChangedAt: prediction == nil ? nil : updatedAt,
            expiryDate: expiryDate,
            expiryType: expiryType,
            product: product)
    }
}

public extension ShoppingItem {
    var isInBasket: Bool {
        status == .pendingCompletion
    }
}

extension ShoppingItem {
    /// The server's copy of an item, in the watch's basket if it was there already.
    /// A basket belongs to the device it was filled on.
    func inBasket(of local: ShoppingItem?) -> ShoppingItem {
        var item = self
        let isInBasket = local?.isInBasket ?? false
        item.status = isInBasket ? .pendingCompletion : .created
        item.expiryDate = isInBasket ? local?.expiryDate : nil
        return item
    }
}

extension InventoryItem {
    var isInKitchen: Bool {
        status == .opened || status == .unopened
    }
}
