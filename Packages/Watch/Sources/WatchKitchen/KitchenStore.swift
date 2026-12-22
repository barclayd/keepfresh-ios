import Foundation
import Models
import Networking
import Observation
import WatchSync

/// The watch app's one source of truth. Changes show at once, are saved, and are sent when they can be.
@MainActor
@Observable
public final class KitchenStore {
    public enum Status: Equatable, Sendable {
        case ready
        case refreshing
        /// Nothing can be sent or fetched until KeepFresh has been opened on the iPhone.
        case needsPhone
        case offline
        case failed
    }

    public private(set) var kitchen: Kitchen
    public private(set) var status: Status = .ready
    /// Set when the server refused a change, so the screen can say so. Clear it once shown.
    public var wasChangeRefused = false

    public let pictures: GroceryPictures
    public let pictureFolder: URL

    private let api: any KitchenAPI
    private let file: KitchenFile
    private let invalidateToken: @Sendable () async -> Void
    private let didSend: @MainActor () -> Void
    private let didSave: @MainActor () -> Void
    private var sending: Task<Bool, Never>?
    private var isRefreshing = false
    private var revision = 0

    public init(
        api: any KitchenAPI,
        file: KitchenFile,
        invalidateToken: @escaping @Sendable () async -> Void = {},
        didSend: @escaping @MainActor () -> Void = {},
        didSave: @escaping @MainActor () -> Void = {})
    {
        self.api = api
        self.file = file
        self.invalidateToken = invalidateToken
        self.didSend = didSend
        self.didSave = didSave
        kitchen = file.load()
        pictureFolder = file.folder
        pictures = GroceryPictures(folder: file.folder) { try await api.getGenmoji(name: $0).imageContentData }
    }

    // MARK: What people do

    public func open(_ item: InventoryItem, expiryDate: Date? = nil) {
        change { $0.open(item.id, expiryDate: expiryDate) }
    }

    public func finish(_ item: InventoryItem, wastePercentage: Int) {
        change { $0.finish(item.id, wastePercentage: wastePercentage) }
    }

    public func add(_ product: Product, to place: StorageLocation?) {
        change { $0.add(product, to: place) }
    }

    public func add(title: String) {
        change { $0.add(title: title) }
    }

    public func removeFromList(_ item: ShoppingItem) {
        change { $0.removeFromList(item.id) }
    }

    public func setInBasket(_ isInBasket: Bool, _ item: ShoppingItem) {
        changeLocally { $0.setInBasket(isInBasket, id: item.id) }
    }

    public func setExpiryDate(_ date: Date, for item: ShoppingItem) {
        changeLocally { $0.setExpiryDate(date, shoppingID: item.id) }
    }

    public func finishShop() {
        change { $0.finishShop() }
    }

    /// Reorders the list on this watch.
    public func moveInList(_ move: (inout [ShoppingItem]) -> Void) {
        changeLocally { move(&$0.shopping) }
    }

    /// Picks up anything ticked off from a widget while the app was away.
    public func reload() {
        guard sending == nil, !isRefreshing else { return }
        kitchen = file.load()
    }

    // MARK: Syncing

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        status = .refreshing

        guard await send() else { return }

        do {
            var startingRevision: Int
            var fetched: (inventory: [InventoryItem], shopping: [ShoppingItem])
            repeat {
                // Anything changed while we were waiting makes the answer out of date.
                startingRevision = revision
                fetched = try await authorised { [api] in
                    async let inventory = api.getInventoryItems()
                    async let shopping = api.getShoppingItems()
                    return try await (inventory, shopping)
                }
            } while startingRevision != revision
            kitchen.merge(inventory: fetched.inventory, shopping: fetched.shopping)
            save()
            status = .ready
        } catch {
            status = Failure(error).status
            return
        }

        await loadRecent()
        await learnShelfLives()
    }

    private func change(_ edit: (inout Kitchen) -> Void) {
        changeLocally(edit)
        Task {
            if await send(), status != .refreshing { status = .ready }
        }
    }

    private func changeLocally(_ edit: (inout Kitchen) -> Void) {
        edit(&kitchen)
        revision += 1
        save()
    }

    private func save() {
        file.save(kitchen)
        didSave()
    }

    /// Sends everything waiting, oldest first. False if something has to wait for later.
    @discardableResult
    private func send() async -> Bool {
        if let sending { return await sending.value }
        let task = Task { await sendAll() }
        sending = task
        return await task.value
    }

    private func sendAll() async -> Bool {
        // Cleared here, not by the caller, so a change made as this finishes starts a new run.
        defer { sending = nil }
        guard !kitchen.outbox.isEmpty else { return true }
        var needsRefresh = false

        while let change = kitchen.outbox.first {
            kitchen.outbox[0].wasAttempted = true
            save()

            do {
                try await authorised { try await self.send(change) }
            } catch {
                switch Failure(error) {
                case let .later(status):
                    self.status = status
                    return false
                case .refused:
                    wasChangeRefused = true
                    needsRefresh = true
                case .unreadableReply:
                    needsRefresh = true
                }
            }

            kitchen.outbox.removeAll { $0.id == change.id }
            revision += 1
            save()
        }

        didSend()
        if needsRefresh, !isRefreshing {
            Task { await refresh() }
        }
        return true
    }

    private func send(_ change: PendingChange) async throws {
        switch change.action {
        case let .updateInventory(id, request):
            try await api.updateInventoryItem(for: id, request)

        case let .addShopping(temporaryID, request):
            if change.wasAttempted, let item = try await alreadyAdded(request) {
                kitchen.confirmAdded(temporaryID, as: item)
            } else if let item = try await api.addShoppingItem(request).last {
                kitchen.confirmAdded(temporaryID, as: item)
            }

        case let .removeShopping(id):
            guard id > 0 else { return }
            try await api.deleteGroceryItem(for: id)

        case let .completeShopping(id):
            guard id > 0 else { return }
            try await api.updateShoppingItem(for: id, UpdateShoppingItemRequest(status: .completed))

        case let .finishShop(request):
            var items = request.shoppingItems.filter { $0.shoppingItemId > 0 }
            if change.wasAttempted {
                // Whatever has left the list was bought the first time round.
                let onList = try await Set(api.getShoppingItems().map(\.id))
                items.removeAll { !onList.contains($0.shoppingItemId) }
            }
            guard !items.isEmpty else { return }
            let bought = try await api.createShoppingSession(CreateShoppingSessionRequest(
                createdAt: request.createdAt,
                updatedAt: request.updatedAt,
                shoppingItems: items))
            kitchen.addBought(bought)
        }
    }

    private func alreadyAdded(_ request: AddShoppingItemRequest) async throws -> ShoppingItem? {
        let known = Set(kitchen.shopping.map(\.id))
        return try await api.getShoppingItems().last {
            !known.contains($0.id) && $0.product?.id == request.productId && ($0.product != nil || $0.title == request.title)
        }
    }

    private func authorised<Value: Sendable>(_ call: () async throws -> Value) async throws -> Value {
        do {
            return try await call()
        } catch let APIError.httpError(statusCode, _) where statusCode == 401 {
            await invalidateToken()
            return try await call()
        }
    }

    // MARK: Learning

    private func loadRecent() async {
        guard let history = try? await api.getInventoryHistory(cursor: nil), !history.isEmpty else { return }
        for item in history.sorted(by: { $0.updatedAt < $1.updatedAt }) {
            kitchen.remember(item.product, keptIn: item.storageLocation)
        }
        save()
    }

    /// Fetches how long each kind of food keeps, once, so dates still work without a signal.
    private func learnShelfLives() async {
        let products = kitchen.shopping.compactMap(\.product) + kitchen.inventory.map(\.product)
        let unknown = Dictionary(products.map { ($0.category.id, $0.id) }, uniquingKeysWith: { first, _ in first })
            .filter { kitchen.shelfLives[$0.key] == nil }
        guard !unknown.isEmpty else { return }

        for (category, product) in unknown {
            guard let preview = try? await api.getInventoryPreview(categoryId: category, productId: product) else { continue }
            kitchen.shelfLives[category] = preview.suggestions
        }
        save()
    }
}

/// What to do about a request that didn't work.
private enum Failure {
    case later(KitchenStore.Status)
    /// The server understood and said no, so asking again won't help.
    case refused
    /// The server did it, but we couldn't read the reply.
    case unreadableReply

    init(_ error: any Error) {
        self = switch error {
        case is AccessTokenError: .later(.needsPhone)
        case is DecodingError: .unreadableReply
        case is URLError: .later(.offline)
        case let APIError.httpError(statusCode, _):
            switch statusCode {
            case 401: .later(.needsPhone)
            case 408, 429, 500...: .later(.failed)
            default: .refused
            }
        default: .later(.failed)
        }
    }

    var status: KitchenStore.Status {
        if case let .later(status) = self { status } else { .failed }
    }
}
