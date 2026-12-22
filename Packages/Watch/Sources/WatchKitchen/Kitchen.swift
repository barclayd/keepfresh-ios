import Extensions
import Foundation
import Models

/// Everything the watch knows, saved as one file so the app and its widgets show the same thing.
public struct Kitchen: Codable, Sendable {
    /// What's in the kitchen, soonest to go off first.
    public internal(set) var inventory: [InventoryItem] = []
    public internal(set) var shopping: [ShoppingItem] = []
    /// Things finished or bought before, offered as one-tap additions to the list.
    public internal(set) var recent: [Product] = []
    /// Where each recent product was last kept, by product ID.
    var recentPlaces: [Int: StorageLocation] = [:]
    public internal(set) var shelfLives: [Int: InventorySuggestionsResponse] = [:]
    public internal(set) var shopStartedAt: Date?
    public internal(set) var refreshedAt: Date?

    var outbox: [PendingChange] = []
    var lastTemporaryID = 0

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
        guard let id, let index = route.firstIndex(where: { $0.id == id }) else {
            return route.first { !$0.isInBasket }
        }
        return (route[(index + 1)...] + route[..<index]).first { !$0.isInBasket }
    }

    public func items(in place: StorageLocation) -> [InventoryItem] {
        inventory.filter { $0.storageLocation == place }
    }

    public func shoppingItem(for product: Product) -> ShoppingItem? {
        shopping.first { $0.product?.id == product.id }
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

    /// Where a product was last kept, or where that kind of food usually goes.
    public func usualPlace(for product: Product) -> StorageLocation? {
        recentPlaces[product.id] ?? shelfLives[product.category.id]?.recommendedStorageLocation
    }

    // MARK: Changing

    /// Ticks or unticks something in the shop. Nothing is sent until the shop is finished.
    public mutating func setInBasket(_ isInBasket: Bool, id: ShoppingItem.ID, now: Date = Date()) {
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

    mutating func setExpiryDate(_ date: Date, shoppingID id: ShoppingItem.ID) {
        guard let index = shopping.firstIndex(where: { $0.id == id }) else { return }
        shopping[index].expiryDate = date
    }

    mutating func open(_ id: InventoryItem.ID, expiryDate: Date?, now: Date = Date()) {
        guard let index = inventory.firstIndex(where: { $0.id == id }) else { return }
        inventory[index].status = .opened
        inventory[index].openedAt = now
        if let expiryDate { inventory[index].expiryDate = expiryDate }
        sortInventory()
        outbox.append(PendingChange(.updateInventory(
            id: id,
            request: UpdateInventoryItemRequest(status: .opened, percentageRemaining: nil, expiryDate: expiryDate))))
    }

    /// Finishes an item. When nothing was wasted and it was the last of its kind, it goes back on
    /// the shopping list, as it does on the iPhone.
    mutating func finish(_ id: InventoryItem.ID, wastePercentage: Int, now: Date = Date()) {
        guard let item = inventory.first(where: { $0.id == id }) else { return }
        inventory.removeAll { $0.id == id }
        outbox.append(PendingChange(.updateInventory(
            id: id,
            request: UpdateInventoryItemRequest(
                status: wastePercentage == 0 ? .consumed : .discarded,
                percentageRemaining: Double(wastePercentage)))))
        remember(item.product, keptIn: item.storageLocation)

        let hasMore = inventory.contains { $0.product.category.id == item.product.category.id }
        if wastePercentage == 0, !hasMore, shoppingItem(for: item.product) == nil {
            add(item.product, to: item.storageLocation, source: .ai, now: now)
        }
    }

    mutating func add(
        _ product: Product,
        to place: StorageLocation?,
        source: ShoppingItemSource = .user,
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
        shopping.removeAll { $0.id == id }
        if id > 0 || outbox.contains(where: { $0.addsShoppingItem(id) && $0.wasAttempted }) {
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
        recent = Array(recent.prefix(30))
        recentPlaces = recentPlaces.filter { id, _ in recent.contains { $0.id == id } }
    }

    private mutating func appendToList(title: String?, product: Product?, request: AddShoppingItemRequest, now: Date) {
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
        outbox.append(PendingChange(.addShopping(temporaryID: lastTemporaryID, request: request)))
    }

    // MARK: Merging with the server

    /// Takes the server's word for everything except what the watch alone knows: the order of the
    /// list, what's in the basket, and changes still waiting to be sent.
    mutating func merge(inventory serverInventory: [InventoryItem], shopping serverShopping: [ShoppingItem], now: Date = Date()) {
        inventory = serverInventory.filter { $0.status == .opened || $0.status == .unopened }

        var remaining = Dictionary(
            serverShopping.filter { $0.status != .completed }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        var merged = shopping.compactMap { local -> ShoppingItem? in
            guard local.id > 0 else {
                return outbox.contains { $0.addsShoppingItem(local.id) } ? local : nil
            }
            guard var item = remaining.removeValue(forKey: local.id) else { return nil }
            item.status = local.isInBasket ? .pendingCompletion : .created
            item.expiryDate = local.isInBasket ? local.expiryDate : nil
            return item
        }
        merged += serverShopping.compactMap { item in
            guard var item = remaining.removeValue(forKey: item.id) else { return nil }
            // A basket belongs to the device it was filled on.
            item.status = .created
            item.expiryDate = nil
            return item
        }
        shopping = merged

        for change in outbox {
            reapply(change)
        }
        sortInventory()
        if basket.isEmpty { shopStartedAt = nil }
        refreshedAt = now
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
            if let expiryDate = request.expiryDate { inventory[index].expiryDate = expiryDate }
        case let .removeShopping(id), let .completeShopping(id):
            shopping.removeAll { $0.id == id }
        case let .finishShop(request):
            let bought = Set(request.shoppingItems.map(\.shoppingItemId))
            shopping.removeAll { bought.contains($0.id) }
        case .addShopping:
            break
        }
    }

    /// The server has given an item added on the watch its real id.
    mutating func confirmAdded(_ temporaryID: Int, as item: ShoppingItem) {
        for index in outbox.indices {
            outbox[index].replaceShoppingID(temporaryID, with: item.id)
        }
        guard let index = shopping.firstIndex(where: { $0.id == temporaryID }) else { return }
        guard !shopping.contains(where: { $0.id == item.id }) else {
            shopping.remove(at: index)
            return
        }
        shopping[index].id = item.id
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

extension PendingChange {
    func addsShoppingItem(_ id: ShoppingItem.ID) -> Bool {
        if case let .addShopping(temporaryID, _) = action { temporaryID == id } else { false }
    }
}

public extension ShoppingItem {
    var isInBasket: Bool {
        status == .pendingCompletion
    }
}
