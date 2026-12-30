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
    private let patience: TimeInterval
    /// False while the saved kitchen can't be read, when saving would replace it with an empty one.
    private var hasLoaded: Bool
    /// Ends with what stopped it, or nil if everything was sent.
    private var sending: Task<Status?, Never>?
    private var isRefreshing = false
    private var isSyncing = false
    private var wantsHistory = false
    /// When the newest update from the iPhone was sent, as they can arrive out of order.
    private var lastUpdate: Date?
    private var hasLoadedOlderHistory = false
    /// Set when what's on screen may not match the server, because it said no to something.
    private var needsRefresh = false
    private var revision = 0
    private var savedContents: Data?

    /// - Parameter patience: how long to keep trying a change that fails while everything else works.
    public init(
        api: any KitchenAPI,
        file: KitchenFile,
        patience: TimeInterval = 60 * 60,
        invalidateToken: @escaping @Sendable () async -> Void = {},
        didSend: @escaping @MainActor () -> Void = {},
        didSave: @escaping @MainActor () -> Void = {})
    {
        self.api = api
        self.file = file
        self.patience = patience
        self.invalidateToken = invalidateToken
        self.didSend = didSend
        self.didSave = didSave
        let saved = try? file.read()
        kitchen = saved ?? Kitchen()
        hasLoaded = saved != nil
        pictureFolder = file.folder
        pictures = GroceryPictures(folder: file.folder) { try await api.getGenmoji(name: $0).imageContentData }
        collectTicks()
    }

    // MARK: What people do

    public func open(_ item: InventoryItem, expiryDate: Date? = nil) {
        change { $0.open(item.id, expiryDate: expiryDate) }
    }

    public func move(_ item: InventoryItem, to place: StorageLocation, expiryDate: Date? = nil) {
        change { $0.move(item.id, to: place, expiryDate: expiryDate) }
    }

    public func addToKitchen(_ product: Product, in place: StorageLocation, expiryDate: Date) {
        change { $0.addToKitchen(product, in: place, expiryDate: expiryDate) }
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

    public func cancelShop() {
        changeLocally { $0.cancelShop() }
    }

    public func finishShop() {
        change { $0.finishShop() }
    }

    /// Reorders the list on this watch.
    public func moveInList(_ move: (inout [ShoppingItem]) -> Void) {
        changeLocally { move(&$0.shopping) }
    }

    /// Picks up anything ticked off from a widget.
    public func collectTicks() {
        loadIfNeeded()
        let ticks = file.ticks()
        guard hasLoaded, !ticks.isEmpty else { return }
        kitchen.apply(ticks)
        if save() { file.remove(ticks) }
    }

    private func loadIfNeeded() {
        guard !hasLoaded, let saved = try? file.read() else { return }
        kitchen = saved
        hasLoaded = true
    }

    // MARK: Syncing

    public func refresh() async {
        wantsHistory = true
        await fetch()
    }

    /// Like `refresh`, but only for what changes often, so it can run every few seconds.
    public func catchUp() async {
        await fetch()
    }

    /// Shows what's changed on the iPhone at once, then checks with the server.
    public func receive(_ update: ListUpdate) {
        collectTicks()
        if hasLoaded, update.sentAt > lastUpdate ?? .distantPast {
            lastUpdate = update.sentAt
            if kitchen.show(update) {
                revision += 1
                save()
            }
        }
        Task { await catchUp() }
    }

    private func fetch() async {
        // Whoever is already refreshing goes round again, as what they've fetched may be too old.
        guard !isRefreshing else {
            needsRefresh = true
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }

        collectTicks()
        guard hasLoaded else { return }

        repeat {
            guard await sync() else { return }
            if wantsHistory {
                wantsHistory = false
                await loadRecent()
                await learnShelfLives()
            }
        } while needsRefresh
    }

    /// Sends what's waiting, then fetches the kitchen. False if none of it could be fetched.
    private func sync() async -> Bool {
        isSyncing = true
        defer { isSyncing = false }

        // Checking every few seconds shouldn't show, nor should trying again hide what's wrong.
        if wantsHistory, status == .ready { status = .refreshing }

        let problem = await send()
        let stuck = problem == nil ? nil : kitchen.outbox.first?.id

        // If the server only failed on one change, everything else can still be brought up to date.
        guard problem == nil || problem == .failed else {
            status = problem ?? .failed
            return false
        }

        do {
            var startingRevision: Int
            var startedAt: Date
            var fetched: Fetched
            repeat {
                // Anything changed while we were waiting makes the answer out of date.
                startingRevision = revision
                startedAt = Date()
                needsRefresh = false
                fetched = try await authorised { [api] in try await Fetched(from: api) }
            } while startingRevision != revision

            // One of them failing shouldn't leave the other out of date.
            guard fetched.inventory != nil || fetched.shopping != nil else {
                status = fetched.problem ?? .failed
                return false
            }
            kitchen.merge(inventory: fetched.inventory, shopping: fetched.shopping, now: startedAt)
            if let problem = fetched.problem {
                save()
                status = problem
                return true
            }
        } catch {
            status = Failure(error).status
            return false
        }

        if let stuck { recordFailure(of: stuck) }
        save()
        status = kitchen.outbox.isEmpty || sending != nil ? .ready : .failed
        return true
    }

    /// The server is working, but not for this change. Gives up in the end, as nothing behind it can be sent.
    private func recordFailure(of id: PendingChange.ID) {
        guard sending == nil, let index = kitchen.outbox.firstIndex(where: { $0.id == id }) else { return }
        kitchen.outbox[index].recordFailure()
        guard kitchen.outbox[index].isStuck(after: patience) else { return }
        kitchen.drop(id)
        wasChangeRefused = true
        needsRefresh = true
    }

    private func change(_ edit: (inout Kitchen) -> Void) {
        changeLocally(edit)
        Task {
            let problem = await send()
            // A refresh that's under way decides the status when it finishes.
            if !isSyncing { status = problem ?? .ready }
        }
    }

    private func changeLocally(_ edit: (inout Kitchen) -> Void) {
        collectTicks()
        edit(&kitchen)
        revision += 1
        save()
    }

    /// False if the kitchen couldn't be saved.
    @discardableResult
    private func save() -> Bool {
        guard hasLoaded else { return false }
        let isSaved = file.save(kitchen)
        // Widgets are only redrawn so many times a day, so don't spend one on a check that found nothing new.
        let contents = kitchen.contents
        if contents == nil || contents != savedContents { didSave() }
        savedContents = isSaved ? contents : nil
        return isSaved
    }

    /// Sends everything waiting, oldest first. Returns what stopped it, if something has to wait for later.
    private func send() async -> Status? {
        if let sending { return await sending.value }
        let task = Task { await sendAll() }
        sending = task
        return await task.value
    }

    private func sendAll() async -> Status? {
        var problem = await settle()
        var hasSent = false

        while problem == nil, var change = kitchen.outbox.first {
            let isRetry = change.isRetry
            let hasWaited = change.hasWaited()
            if !isRetry {
                change.listBefore = Set(kitchen.shopping.map(\.id))
                change.inventoryBefore = Set(kitchen.inventory.map(\.id))
                kitchen.outbox[0] = change
                save()
            }

            do {
                try await authorised { [change] in try await self.send(change, isRetry: isRetry, hasWaited: hasWaited) }
                kitchen.outbox.removeAll { $0.id == change.id }
                if let target = change.target { kitchen.renew(target) }
                hasSent = true
            } catch {
                switch Failure(error) {
                case let .later(status):
                    problem = status
                    continue
                case .refused:
                    kitchen.drop(change.id)
                    wasChangeRefused = true
                    needsRefresh = true
                case .unreadableReply:
                    kitchen.outbox.removeAll { $0.id == change.id }
                    hasSent = true
                    needsRefresh = true
                }
            }

            revision += 1
            save()
        }

        // Cleared here, not by the caller, so a change made as this finishes starts a new run.
        sending = nil
        if hasSent { didSend() }
        if needsRefresh, !isRefreshing, problem == nil || problem == .failed {
            Task { await refresh() }
        }
        return problem
    }

    /// Drops what's been overtaken while it waited. Ends with what stopped it, if that would stop sending too.
    private func settle() async -> Status? {
        let startedAt = Date()
        let targets = kitchen.outbox.filter { $0.hasWaited(now: startedAt) }.compactMap(\.target)
        guard !targets.isEmpty else { return nil }

        let hasFood = targets.contains { if case .food = $0 { true } else { false } }
        let hasListItem = targets.contains { if case .listItem = $0 { true } else { false } }
        do {
            let inventory = hasFood ? try await authorised { [api] in try await api.getInventoryItems() } : nil
            let shopping = hasListItem ? try await authorised { [api] in try await api.getShoppingItems() } : nil
            if kitchen.settle(inventory: inventory, shopping: shopping, now: startedAt) {
                needsRefresh = true
                revision += 1
                save()
            }
            return nil
        } catch {
            // The server may still take the changes even though it couldn't be asked.
            let status = Failure(error).status
            return status == .failed ? nil : status
        }
    }

    private func send(_ change: PendingChange, isRetry: Bool, hasWaited: Bool) async throws {
        let listBefore = change.listBefore ?? []

        switch change.action {
        case let .updateInventory(id, request):
            try await api.updateInventoryItem(for: id, request)

        case let .addInventory(temporaryID, categoryID, request):
            let inventoryBefore = change.inventoryBefore ?? []
            if isRetry, let earlier = try await alreadyInKitchen(request, since: inventoryBefore) {
                kitchen.confirmAddedToKitchen(temporaryID, as: earlier.id, prediction: earlier.consumptionPrediction)
                return
            }
            // Worked out as late as this so it can use everything bought and eaten up to now.
            let preview = try? await api.getInventoryPreview(categoryId: categoryID, productId: request.productId)
            let prediction = preview?.predictions.usagePercentageFromHistory
            let id = try await add(request.predicting(prediction), to: inventoryBefore)
            kitchen.confirmAddedToKitchen(temporaryID, as: id, prediction: prediction)

        case let .addShopping(temporaryID, request):
            let earlier = isRetry || hasWaited ? try await alreadyAdded(request, since: listBefore) : nil
            let item = if let earlier { earlier } else { try await add(request, to: listBefore) }
            kitchen.confirmAdded(temporaryID, as: item)

        case let .removeShopping(id):
            guard id > 0 else { return }
            do {
                try await api.deleteGroceryItem(for: id)
            } catch {
                // The server also says no to removing what has already gone.
                guard case .refused = Failure(error), try await !onServer(api.getShoppingItems).contains(where: { $0.id == id }) else {
                    throw error
                }
            }

        case let .completeShopping(id):
            guard id > 0 else { return }
            try await api.updateShoppingItem(for: id, UpdateShoppingItemRequest(status: .completed))

        case let .finishShop(request):
            var items = request.shoppingItems.filter { $0.shoppingItemId > 0 }
            if isRetry || hasWaited {
                // Whatever has left the list was bought the first time round.
                let onList = try await Set(onServer(api.getShoppingItems).map(\.id))
                items.removeAll { !onList.contains($0.shoppingItemId) }
            }
            guard !items.isEmpty else { return }
            let bought = try await api.createShoppingSession(request.with(items))
            kitchen.addBought(bought)
        }
    }

    private func add(_ request: AddShoppingItemRequest, to list: Set<ShoppingItem.ID>) async throws -> ShoppingItem {
        do {
            if let item = try await api.addShoppingItem(request).last { return item }
        } catch is DecodingError {
            // It was added, but the reply doesn't say what as.
        }
        guard let item = try await alreadyAdded(request, since: list) else { throw CheckFailed() }
        return item
    }

    private func add(_ request: AddInventoryItemRequest, to inventory: Set<InventoryItem.ID>) async throws -> InventoryItem.ID {
        do {
            let reply = try await api.addInventoryItem(request)
            if let id = reply.inventoryItemId ?? reply.inventoryItemIds?.last { return id }
        } catch is DecodingError {
            // It was added, but the reply doesn't say what as.
        }
        guard let item = try await alreadyInKitchen(request, since: inventory) else { throw CheckFailed() }
        return item.id
    }

    private func alreadyInKitchen(
        _ request: AddInventoryItemRequest,
        since inventory: Set<InventoryItem.ID>) async throws -> InventoryItem?
    {
        try await onServer(api.getInventoryItems).last {
            !inventory.contains($0.id) && $0.product.id == request.productId
        }
    }

    private func alreadyAdded(
        _ request: AddShoppingItemRequest,
        since list: Set<ShoppingItem.ID>) async throws -> ShoppingItem?
    {
        try await onServer(api.getShoppingItems).last {
            !list.contains($0.id) && $0.product?.id == request.productId && ($0.product != nil || $0.title == request.title)
        }
    }

    /// What the server has, to check whether something has already happened. If we can't tell, the
    /// change has to wait. It hasn't been refused.
    private func onServer<Value: Sendable>(_ fetch: () async throws -> Value) async throws -> Value {
        do {
            return try await fetch()
        } catch {
            guard case .later = Failure(error) else { throw CheckFailed() }
            throw error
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
        guard var page = try? await api.getInventoryHistory(cursor: nil), !page.isEmpty else { return }
        for item in page.sorted(by: { $0.updatedAt < $1.updatedAt }) {
            kitchen.remember(item.product, keptIn: item.storageLocation)
        }

        // The server sends ten at a time. Go further back once, to have enough to browse.
        if !hasLoadedOlderHistory {
            hasLoadedOlderHistory = true
            for _ in 1...4 where kitchen.recent.count < Kitchen.recentLimit {
                guard let oldest = page.map(\.updatedAt).min(),
                      let older = try? await api.getInventoryHistory(cursor: oldest), !older.isEmpty
                else { break }
                page = older
                for item in older.sorted(by: { $0.updatedAt > $1.updatedAt }) {
                    kitchen.recall(item.product, keptIn: item.storageLocation)
                }
            }
        }
        save()
    }

    /// Fetches how long each kind of food keeps, once, so dates still work without a signal.
    private func learnShelfLives() async {
        await learnShelfLives(of: kitchen.shopping.compactMap(\.product) + kitchen.inventory.map(\.product))
        await learnShelfLives(of: kitchen.recent)
    }

    private func learnShelfLives(of products: [Product]) async {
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

private extension AddInventoryItemRequest {
    func predicting(_ usage: Int?) -> AddInventoryItemRequest {
        AddInventoryItemRequest(
            item: .init(
                expiryDate: item.expiryDate,
                storageLocation: item.storageLocation,
                status: item.status,
                expiryType: item.expiryType,
                consumptionPrediction: usage,
                consumptionPredictionChangedAt: item.consumptionPredictionChangedAt),
            productId: productId,
            quantity: quantity)
    }
}

/// We don't know whether the server did something, so ask again later.
private struct CheckFailed: Error {}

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

/// Both lists, fetched together, so one of them failing doesn't lose the other.
private struct Fetched {
    let inventory: [InventoryItem]?
    let shopping: [ShoppingItem]?
    let problem: KitchenStore.Status?

    init(from api: any KitchenAPI) async throws {
        async let inventoryResult = Self.result { try await api.getInventoryItems() }
        async let shoppingResult = Self.result { try await api.getShoppingItems() }
        let (inventory, shopping) = await (inventoryResult, shoppingResult)

        let errors = [inventory.failure, shopping.failure].compactMap(\.self)
        // Thrown so that both are asked for again with a new access token.
        if let error = errors.first(where: { if case APIError.httpError(401, _) = $0 { true } else { false } }) {
            throw error
        }
        self.inventory = try? inventory.get()
        self.shopping = try? shopping.get()
        problem = errors.first.map { Failure($0).status }
    }

    private static func result<Value: Sendable>(
        _ work: @Sendable () async throws -> Value) async -> Result<Value, any Error>
    {
        do {
            return try await .success(work())
        } catch {
            return .failure(error)
        }
    }
}

private extension Result {
    var failure: Failure? {
        if case let .failure(error) = self { error } else { nil }
    }
}
