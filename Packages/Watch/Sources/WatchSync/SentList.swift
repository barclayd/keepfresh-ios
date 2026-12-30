import Foundation
import Models

/// What the watch was last told about the iPhone's shopping list, to work out what to tell it next.
public struct SentList: Sendable {
    private var shown: Set<Shown> = []
    private var ids: Set<ShoppingItem.ID> = []
    private var removed: [ShoppingItem.ID] = []

    public init() {}

    /// The list to send, or nil if the watch wouldn't show anything differently.
    public mutating func update(to items: [ShoppingItem]) -> ListUpdate? {
        let ready = Self.ready(items)
        let nowShown = Set(ready.map(Shown.init))
        let nowIDs = Set(items.map(\.id).filter { $0 > 0 })
        let gone = ids.subtracting(nowIDs)
        guard nowShown != shown || !gone.isEmpty else { return nil }

        shown = nowShown
        ids = nowIDs
        // Remembered for a while, as the watch may only get the latest update.
        removed = (removed.filter { !nowIDs.contains($0) } + gone.sorted()).suffix(50)
        return ListUpdate(items: ready, removed: removed)
    }

    /// The list to send whether or not it has changed, so that the watch fetches everything else.
    public mutating func updateAnyway(to items: [ShoppingItem]) -> ListUpdate {
        update(to: items) ?? ListUpdate(items: Self.ready(items), removed: removed)
    }

    /// An item has a temporary id until the server has saved it, and may not be named yet.
    private static func ready(_ items: [ShoppingItem]) -> [ShoppingItem] {
        items.filter { $0.id > 0 && $0.hasName }
    }
}

/// The parts of an item that the watch takes from the iPhone. Each device has its own basket.
private struct Shown: Hashable {
    let id: ShoppingItem.ID
    let title: String?
    let productID: Product.ID?
    let place: StorageLocation?
    let isCompleted: Bool

    init(_ item: ShoppingItem) {
        id = item.id
        title = item.title
        productID = item.product?.id
        place = item.storageLocation
        isCompleted = item.status == .completed
    }
}

public extension ShoppingItem {
    /// An item is added before it's named on the iPhone, so there's nothing to show yet.
    var hasName: Bool {
        product != nil || !(title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
