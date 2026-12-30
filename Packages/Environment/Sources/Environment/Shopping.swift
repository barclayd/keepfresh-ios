import Foundation
import Models
import Networking
import Notifications
import SwiftUI

public enum ShoppingMode {
    case initial, active, completed
}

public enum ShoppingCompletionError: LocalizedError, Equatable {
    case itemNotFound
    case itemNotSynced
    case alreadyInProgress

    public var errorDescription: String? {
        switch self {
        case .itemNotFound:
            "This item is no longer on your shopping list. Refresh the list and try again."
        case .itemNotSynced:
            "This item hasn't finished saving to your shopping list. Please try again shortly."
        case .alreadyInProgress:
            "This item is already being added to your inventory."
        }
    }
}

@Observable
@MainActor
public final class Shopping {
    public var items: [ShoppingItem] = [] {
        didSet {
            updateCaches()
        }
    }

    public var state: FetchState = .loading

    public var shoppingMode: ShoppingMode = .initial
    public var shoppingModeStartDate: Date? {
        didSet {
            if let date = shoppingModeStartDate {
                UserDefaults.standard.set(date, forKey: shoppingModeStartTimeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: shoppingModeStartTimeKey)
            }
        }
    }

    private let shoppingModeStartTimeKey = "shoppingModeStartDate"

    let api = KeepFreshAPI()
    @ObservationIgnored var itemsAPI: any ShoppingItemsAPI = KeepFreshAPI()
    private let cache = ShoppingCache.shared
    private var refreshGeneration = 0
    private var tempIdCounter: Int = -1
    private var completingItemIds: Set<Int> = []
    /// Temporary ids of the items being added, until the server replies with their real ones.
    private var addingItemIds: Set<Int> = []
    private var activityImageTask: Task<Void, Never>?
    private var activityImageNames: Set<String> = []

    public private(set) var itemsByStorageLocation: [StorageLocation: [ShoppingItem]] = [:]
    public var itemsWithoutStorageLocation: [ShoppingItem] {
        items.filter { $0.storageLocation == nil }
    }

    public private(set) var categoriesByStorageLocation: [StorageLocation: [CategoryDetails]] = [:]

    // MARK: - Shopping Mode

    public var upNextStorageLocation: StorageLocation? {
        for location in StorageLocation.allCases {
            if let items = itemsByStorageLocation[location],
               items.contains(where: { $0.status == .created })
            {
                return location
            }
        }
        return nil
    }

    public var upNextItem: ShoppingItem? {
        guard let location = upNextStorageLocation,
              let items = itemsByStorageLocation[location]
        else {
            return nil
        }
        return items.first(where: { $0.status == .created })
    }

    public func shoppingModeItems(for storageLocation: StorageLocation, category: CategoryDetails) -> [ShoppingItem] {
        let locationItems = itemsByStorageLocation[storageLocation] ?? []
        return locationItems.filter {
            $0.product?.category.id == category.id &&
                $0.id != upNextItem?.id &&
                $0.status == .created
        }
    }

    // MARK: - Pending Items

    public var pendingItems: [ShoppingItem] {
        items.filter { $0.status == .pendingCompletion }
    }

    public var shoppingModeItemsWithoutStorageLocation: [ShoppingItem] {
        itemsWithoutStorageLocation.filter { $0.status == .created }
    }

    public var hasPendingItems: Bool {
        items.contains { $0.status == .pendingCompletion }
    }

    public func markItemPendingCompletion(id: Int, expiryDate: Date? = nil) {
        guard let index = findItem(id: id) else { return }

        items[index].status = .pendingCompletion
        items[index].updatedAt = Date()

        if let expiryDate {
            items[index].expiryDate = expiryDate
        }

        saveItems()
    }

    public func resetShoppingModeItems() {
        for index in items.indices {
            if items[index].status == .pendingCompletion {
                items[index].status = .created
                items[index].expiryDate = nil
                items[index].updatedAt = Date()
            }
        }
        shoppingModeStartDate = nil
    }

    public func updateItemExpiryDate(id: Int, expiryDate: Date) {
        guard let index = findItem(id: id) else { return }
        items[index].expiryDate = expiryDate
        items[index].updatedAt = Date()
        saveItems()
    }

    public func startShoppingMode() {
        guard shoppingMode == .initial,
              ShoppingActivityAttributes.ContentState(items: items).totalCount > 0 else { return }

        for index in items.indices where items[index].storageLocation != nil {
            if let categoryId = items[index].product?.category.id,
               let storageLocation = items[index].storageLocation,
               let shelfLife = SuggestionsCache.shared.getSuggestions(for: categoryId)?.shelfLifeInDays,
               let expiryInDays = shelfLife[.unopened][storageLocation]
            {
                items[index].expiryDate = Calendar.current.date(byAdding: .day, value: expiryInDays, to: Date())
            } else {
                items[index].expiryDate = Date()
            }
        }

        shoppingMode = .active
        shoppingModeStartDate = Date()
        saveItems()
        ShoppingActivityController.shared.start(startedAt: shoppingModeStartDate!)
        prepareActivityImages()
    }

    public func completeShoppingSession() {
        ShoppingActivityController.shared.finish()
        activityImageTask?.cancel()
        let pendingItemIds = Set(pendingItems.map(\.id))
        items.removeAll { pendingItemIds.contains($0.id) }
        shoppingModeStartDate = nil
        shoppingMode = .initial
    }

    public func endShopWithoutSaving() {
        ShoppingActivityController.shared.finish()
        activityImageTask?.cancel()
        shoppingModeStartDate = nil
        resetShoppingModeItems()
        shoppingMode = .initial
    }

    public init(items: [ShoppingItem] = []) {
        self.items = cache.load()
        if self.items.isEmpty {
            self.items = items
        } else {
            state = .loaded
        }
        updateCaches()

        loadShoppingModeStartDate()
        resumeShoppingMode()
        cache.onExternalChange = { [weak self] items in
            self?.items = items
        }
        if shoppingMode == .active {
            Task { await ShoppingActivityController.shared.update() }
            prepareActivityImages()
        } else {
            ShoppingActivityController.shared.finish()
        }
    }

    private func loadShoppingModeStartDate() {
        shoppingModeStartDate = UserDefaults.standard.object(forKey: shoppingModeStartTimeKey) as? Date
    }

    private func resumeShoppingMode() {
        guard hasPendingItems || shoppingModeStartDate != nil else { return }
        shoppingMode = .active

        guard shoppingModeStartDate == nil else { return }
        shoppingModeStartDate = Date()
    }

    private func updateCaches() {
        itemsByStorageLocation = Dictionary(
            grouping: items.filter { $0.storageLocation != nil },
            by: \.storageLocation!)

        var categoriesCache: [StorageLocation: [CategoryDetails]] = [:]
        for (location, locationItems) in itemsByStorageLocation {
            var seenIds = Set<Int>()
            var categories: [CategoryDetails] = []
            for item in locationItems {
                if let category = item.product?.category, !seenIds.contains(category.id) {
                    seenIds.insert(category.id)
                    categories.append(category)
                }
            }
            categoriesCache[location] = categories.sorted { $0.name < $1.name }
        }
        categoriesByStorageLocation = categoriesCache

        saveItems()
        if shoppingMode == .active {
            Task { await ShoppingActivityController.shared.update() }
            if Set(items.compactMap({ $0.product?.category.icon })) != activityImageNames {
                prepareActivityImages()
            }
        }
    }

    private func saveItems() {
        do { try cache.saveImmediately(items) }
        catch { print("Failed to persist shopping basket: \(error)") }
    }

    /// Front-load artwork for the full list while the app has network access.
    /// Picking up an item never waits for an image or for a server request.
    public func prepareActivityImages() {
        activityImageTask?.cancel()
        var seen: Set<String> = []
        let names = items.compactMap { $0.product?.category.icon }.filter { seen.insert($0).inserted }
        activityImageNames = seen
        activityImageTask = Task {
            for name in names {
                guard !Task.isCancelled else { return }
                guard !ShoppingActivityImages.contains(name) else { continue }
                do {
                    let response = try await api.getGenmoji(name: name)
                    guard !Task.isCancelled, let data = response.imageContentData else { continue }
                    try ShoppingActivityImages.save(data, named: name)
                    await ShoppingActivityController.shared.update()
                } catch {
                    // Use the matching storage symbol until artwork is available.
                    continue
                }
            }
        }
    }

    private func findItem(id: Int) -> Int? {
        items.firstIndex(where: { $0.id == id })
    }

    public func findItem(barcode: String) -> ShoppingItem? {
        items.first(where: { $0.product?.barcode == barcode })
    }

    private func mergeItems(local: [ShoppingItem], server: [ShoppingItem], startingIds: Set<Int>) -> [ShoppingItem] {
        let removedIds = startingIds.subtracting(local.map(\.id))
        let validLocal = local.filter { $0.id > 0 }
        let tempItems = local.filter { $0.id <= 0 }

        var serverById = Dictionary(uniqueKeysWithValues: server.filter { !removedIds.contains($0.id) }.map { ($0.id, $0) })
        var result: [ShoppingItem] = []

        for localItem in validLocal {
            if let serverItem = serverById[localItem.id] {
                if localItem.status == .pendingCompletion {
                    result.append(localItem)
                } else {
                    let useServer = serverItem.updatedAt > localItem.updatedAt
                    if useServer, localItem.looksTheSame(as: serverItem) {
                        // The list draws rows by `uuid`, so a new one mid-typing would drop the keyboard.
                        var item = localItem
                        item.updatedAt = serverItem.updatedAt
                        result.append(item)
                    } else {
                        result.append(useServer ? serverItem : localItem)
                    }
                }
                serverById.removeValue(forKey: localItem.id)
            } else if !startingIds.contains(localItem.id) {
                // Keep additions made during this refresh, but drop stale saved entries.
                result.append(localItem)
            }
        }

        result.append(contentsOf: serverById.values)
        result.append(contentsOf: tempItems)

        return result
    }

    public func moveItem(
        itemId _: Int,
        fromIndex sourceIndex: Int,
        toIndex destinationIndex: Int,
        in storageLocation: StorageLocation)
    {
        let itemsInLocation = items.filter { $0.storageLocation == storageLocation }
        guard sourceIndex < itemsInLocation.count,
              destinationIndex <= itemsInLocation.count else { return }
        let itemToMove = itemsInLocation[sourceIndex]

        guard let actualIndex = items.firstIndex(where: { $0.id == itemToMove.id }) else { return }

        items.remove(at: actualIndex)

        let itemsBeforeDestination = items.filter { $0.storageLocation == storageLocation }
        let targetIndex = min(destinationIndex, itemsBeforeDestination.count)
        let insertionPoints = items.enumerated().filter { $0.element.storageLocation == storageLocation }.map(\.offset)
        let insertIndex = insertionPoints.count > targetIndex ? insertionPoints[targetIndex] : items.count

        items.insert(itemToMove, at: insertIndex)
    }

    public func moveNonStorageLocationItem(
        itemId _: Int,
        fromIndex sourceIndex: Int,
        toIndex destinationIndex: Int)
    {
        let itemsWithoutLocation = items.filter { $0.storageLocation == nil }
        guard sourceIndex < itemsWithoutLocation.count,
              destinationIndex <= itemsWithoutLocation.count else { return }
        let itemToMove = itemsWithoutLocation[sourceIndex]

        guard let actualIndex = items.firstIndex(where: { $0.id == itemToMove.id }) else { return }

        items.remove(at: actualIndex)

        let itemsBeforeDestination = items.filter { $0.storageLocation == nil }
        let targetIndex = min(destinationIndex, itemsBeforeDestination.count)
        let insertionPoints = items.enumerated().filter { $0.element.storageLocation == nil }.map(\.offset)
        let insertIndex = insertionPoints.count > targetIndex ? insertionPoints[targetIndex] : items.count

        items.insert(itemToMove, at: insertIndex)
    }

    public func moveItem(
        itemId: Int,
        to targetStorageLocation: StorageLocation,
        atIndex targetIndex: Int)
    {
        guard let index = findItem(id: itemId) else { return }

        var item = items[index]
        let sourceLocation = item.storageLocation
        let locationChanged = sourceLocation != targetStorageLocation

        if locationChanged {
            item.storageLocation = targetStorageLocation
            item.updatedAt = Date()
        }

        items.remove(at: index)

        let targetItems = items.filter { $0.storageLocation == targetStorageLocation }
        let safeIndex = min(targetIndex, targetItems.count)
        let insertionPoints = items.enumerated().filter { $0.element.storageLocation == targetStorageLocation }.map(\.offset)
        let insertIndex = insertionPoints.count > safeIndex ? insertionPoints[safeIndex] : items.count

        items.insert(item, at: insertIndex)

        if locationChanged {
            updateItem(id: itemId, request: .init(storageLocation: targetStorageLocation))
        }
    }

    public func fetchItems() async {
        await fetchItems { try await self.itemsAPI.getShoppingItems() }
    }

    func fetchItems(fetch: () async throws -> [ShoppingItem]) async {
        if items.isEmpty {
            state = .loading
        }

        refreshGeneration += 1
        let generation = refreshGeneration
        let startingIds = Set(items.map(\.id))
        do {
            let serverItems = try await fetch()
            guard generation == refreshGeneration else { return }
            let localItems = items
            items = mergeItems(local: localItems, server: serverItems, startingIds: startingIds)
            state = .loaded
            let knownIds = startingIds.union(localItems.map(\.id))
            sendUnsentItems(unseen: serverItems.filter { !knownIds.contains($0.id) })
        } catch {
            guard generation == refreshGeneration else { return }
            if items.isEmpty {
                state = .error
            }
            print("Failed to fetch shopping items: \(error)")
        }
    }

    @discardableResult
    public func addItem(request: AddShoppingItemRequest, categoryId: Int?) async -> Int? {
        do {
            let newItems = try await itemsAPI.addShoppingItem(request)

            items.append(contentsOf: newItems)

            let itemId = newItems.last?.id

            guard let categoryId, let productId = request.productId else { return itemId }

            guard SuggestionsCache.shared.getSuggestions(for: categoryId) == nil else {
                return itemId
            }

            let response = try await api.getInventoryPreview(categoryId: categoryId, productId: productId)

            await SuggestionsCache.shared.saveSuggestions(categoryId: categoryId, categorySuggestions: response.suggestions)

            return itemId

        } catch {
            print("Adding shopping item failed with error: \(error)")

            if let urlError = error as? URLError {
                print("URL Error details: \(urlError.localizedDescription)")
            }

            if let httpError = error as? DecodingError {
                print("Decoding error: \(httpError)")
            }

            print("Full error details: \(String(describing: error))")

            return nil
        }
    }

    public func addItemWithoutStorageLocation() {
        // Unsent items keep their ids when the app restarts, so start below them.
        let tempId = min(tempIdCounter, (items.map(\.id).min() ?? 0) - 1)
        tempIdCounter = tempId - 1

        let tempItem = ShoppingItem(
            id: tempId,
            title: "",
            createdAt: Date(),
            updatedAt: Date(),
            source: .user,
            status: .created,
            storageLocation: nil,
            product: nil)

        items.append(tempItem)
        sendNewItem(id: tempId)
    }

    /// Adds an item that only has a temporary id to the server. If it fails, the next fetch or edit tries again.
    private func sendNewItem(id tempId: Int) {
        guard addingItemIds.insert(tempId).inserted else { return }

        Task {
            defer { addingItemIds.remove(tempId) }
            guard let index = findItem(id: tempId) else { return }

            do {
                let newItems = try await itemsAPI.addShoppingItem(AddShoppingItemRequest(
                    title: items[index].title,
                    source: .user,
                    storageLocation: items[index].storageLocation,
                    productId: nil,
                    quantity: nil))

                if let newItem = newItems.first {
                    finishAdding(id: tempId, as: newItem)
                }
            } catch {
                print("Adding shopping item failed with error: \(error)")

                if let urlError = error as? URLError {
                    print("URL Error details: \(urlError.localizedDescription)")
                }

                if let httpError = error as? DecodingError {
                    print("Decoding error: \(httpError)")
                }

                print("Full error details: \(String(describing: error))")
            }
        }
    }

    /// Swaps in the real id, then sends whatever changed while the item was being added.
    private func finishAdding(id tempId: Int, as newItem: ShoppingItem) {
        // A fetch may have brought in the server's copy already.
        items.removeAll { $0.id == newItem.id }

        guard let index = findItem(id: tempId) else {
            // Removed while it was being added.
            deleteItem(id: newItem.id)
            return
        }

        var item = items[index]
        item.id = newItem.id
        // Never older than the server's copy, or a fetch could bring back its old title.
        item.updatedAt = max(item.updatedAt, newItem.updatedAt)
        items[index] = item

        if (item.title ?? "") != (newItem.title ?? "") || item.storageLocation != newItem.storageLocation {
            updateItem(id: item.id, request: .init(title: item.title, storageLocation: item.storageLocation))
        }
    }

    /// Sends again the additions that failed. `unseen` is what's new on the server: if it has one of them
    /// after all, only the reply was lost, so that row is used rather than adding another.
    private func sendUnsentItems(unseen: [ShoppingItem]) {
        var unseen = unseen

        for item in items where item.id <= 0 && !addingItemIds.contains(item.id) {
            // Nothing worth sending until it has a name.
            guard let title = item.title, !title.isEmpty else { continue }

            if let match = unseen.firstIndex(where: { $0.product == nil && $0.title == title }) {
                finishAdding(id: item.id, as: unseen.remove(at: match))
            } else {
                sendNewItem(id: item.id)
            }
        }
    }

    public func addItem(barcode: String) {
        Task {
            do {
                let newItem = try await api.addShoppingItemByBarcode(barcode: barcode)

                items.append(newItem)

                guard let categoryId = newItem.product?.category.id, let productId = newItem.product?.id else { return }

                guard SuggestionsCache.shared.getSuggestions(for: categoryId) == nil else {
                    return
                }

                let response = try await api.getInventoryPreview(categoryId: categoryId, productId: productId)

                await SuggestionsCache.shared.saveSuggestions(categoryId: categoryId, categorySuggestions: response.suggestions)

            } catch {
                print("Adding shopping item by barcode failed with error: \(error)")

                if let urlError = error as? URLError {
                    print("URL Error details: \(urlError.localizedDescription)")
                }

                if let httpError = error as? DecodingError {
                    print("Decoding error: \(httpError)")
                }

                print("Full error details: \(String(describing: error))")
            }
        }
    }

    public func updateItem(id: Int, request: UpdateShoppingItemRequest) {
        guard id > 0 else {
            // The server doesn't have it yet. If it's being added, `finishAdding` sends the change.
            if findItem(id: id) != nil, !addingItemIds.contains(id) {
                Task { await fetchItems() }
            }
            return
        }

        Task {
            do {
                try await itemsAPI.updateShoppingItem(for: id, request)
            } catch {
                print("Updating shopping item failed with error: \(error)")

                if let urlError = error as? URLError {
                    print("URL Error details: \(urlError.localizedDescription)")
                }

                if let httpError = error as? DecodingError {
                    print("Decoding error: \(httpError)")
                }

                print("Full error details: \(String(describing: error))")
            }
        }
    }

    public func updateItemByUUID(uuid: UUID, title: String) {
        guard let index = items.firstIndex(where: { $0.uuid == uuid }) else {
            return
        }

        // The view also saves when it disappears, whether or not the title has changed.
        if items[index].title != title {
            items[index].title = title
            items[index].updatedAt = Date()
        }

        updateItem(id: items[index].id, request: .init(title: title))
    }

    public func deleteItemByUUID(uuid: UUID) {
        guard let index = items.firstIndex(where: { $0.uuid == uuid }) else {
            return
        }

        let idToRemove = items[index].id

        items.remove(at: index)

        // If it's still being added, `finishAdding` deletes it from the server.
        guard idToRemove > 0 else { return }

        Task {
            do {
                try await itemsAPI.deleteGroceryItem(for: idToRemove)
            } catch {
                print("Updating shopping item failed with error: \(error)")

                if let urlError = error as? URLError {
                    print("URL Error details: \(urlError.localizedDescription)")
                }

                if let httpError = error as? DecodingError {
                    print("Decoding error: \(httpError)")
                }

                print("Full error details: \(String(describing: error))")
            }
        }
    }

    public func updateItemStorageLocation(id: Int, storageLocation: StorageLocation) {
        guard let index = findItem(id: id) else { return }

        items[index].storageLocation = storageLocation
        items[index].updatedAt = Date()

        updateItem(id: id, request: .init(storageLocation: storageLocation))
    }

    public func updateItemTitle(id: Int, title: String) {
        guard let index = findItem(id: id) else { return }

        items[index].title = title
        items[index].updatedAt = Date()

        updateItem(id: id, request: .init(title: title))
    }

    public func updateItemStatus(id: Int, status: ShoppingItemStatus) {
        guard let index = findItem(id: id) else { return }

        items[index].status = status

        updateItem(id: id, request: .init(status: status))
    }

    public func updateItemWithoutStorageLocationStatus(uuid: UUID, to status: ShoppingItemStatus) {
        guard let index = items.firstIndex(where: { $0.uuid == uuid }) else {
            return
        }

        let idToUpdate = items[index].id

        items.remove(at: index)

        updateItem(id: idToUpdate, request: .init(status: status))
    }

    public func deleteItem(id: Int) {
        guard id > 0 else {
            // If it's still being added, `finishAdding` deletes it from the server.
            if let index = findItem(id: id) {
                items.remove(at: index)
            }
            return
        }

        Task {
            do {
                try await itemsAPI.deleteGroceryItem(for: id)

                if let index = findItem(id: id) {
                    items.remove(at: index)
                }
            } catch {
                print("error deleting item: \(error)")
                return
            }
        }
    }

    public func markItemAsComplete(
        shoppingItemId: Int,
        expiryDate: Date) async throws -> InventoryItem
    {
        try await markItemAsComplete(
            shoppingItemId: shoppingItemId,
            expiryDate: expiryDate,
            complete: { id, request in
                try await self.api.completeShoppingItem(for: id, request)
            })
    }

    // Keep the request injectable so failure and concurrent list changes can be verified without a live account.
    func markItemAsComplete(
        shoppingItemId: Int,
        expiryDate: Date,
        complete: (Int, CompleteShoppingItemRequest) async throws -> InventoryItem) async throws -> InventoryItem
    {
        guard findItem(id: shoppingItemId) != nil else {
            throw ShoppingCompletionError.itemNotFound
        }
        guard shoppingItemId > 0 else {
            throw ShoppingCompletionError.itemNotSynced
        }
        guard completingItemIds.insert(shoppingItemId).inserted else {
            throw ShoppingCompletionError.alreadyInProgress
        }
        defer { completingItemIds.remove(shoppingItemId) }

        let inventoryItem = try await complete(shoppingItemId, CompleteShoppingItemRequest(expiryDate: expiryDate))

        // The list may have changed while awaiting the server. Remove by identity only after success.
        items.removeAll { $0.id == shoppingItemId }
        return inventoryItem
    }
}

private extension ShoppingItem {
    /// Only for an item without a product, as a product can change in more ways than its name.
    func looksTheSame(as other: ShoppingItem) -> Bool {
        product == nil && other.product == nil
            && (title ?? "") == (other.title ?? "")
            && storageLocation == other.storageLocation
            && status == other.status
    }
}
