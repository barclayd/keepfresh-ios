import Foundation
import Models

/// The shopping list as the iPhone has it, sent to the watch as soon as it changes.
public struct ListUpdate: Codable, Equatable, Sendable {
    public let sentAt: Date
    public let items: [ShoppingItem]
    /// Taken off the list. An item that's only missing may not have reached the iPhone yet.
    public let removed: [ShoppingItem.ID]

    private static let key = "listUpdate"

    public init(sentAt: Date = Date(), items: [ShoppingItem], removed: [ShoppingItem.ID] = []) {
        self.sentAt = sentAt
        self.items = items
        self.removed = removed
    }

    init?(_ message: [String: Any]) {
        guard
            let data = message[Self.key] as? Data,
            let update = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        self = update
    }

    var message: [String: Any]? {
        (try? JSONEncoder().encode(self)).map { [Self.key: $0] }
    }
}
