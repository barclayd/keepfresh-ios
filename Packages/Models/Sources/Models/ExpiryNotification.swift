import Foundation

/// What comes with a notification about food that needs eating, and the names of its buttons.
///
/// The iPhone makes a category for each set of buttons. The watch only shows its own design for
/// categories it knows by name, so both take the names from here.
public struct ExpiryNotification: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case open
        case finish
        case move(StorageLocation)

        public var identifier: String {
            switch self {
            case .open: "MARK_AS_OPEN"
            case .finish: "MARK_AS_DONE"
            case let .move(place): "MOVE_TO_\(place.rawValue.uppercased())"
            }
        }

        public init?(identifier: String) {
            let all = [.open, .finish] + StorageLocation.allCases.map(Self.move)
            guard let action = all.first(where: { $0.identifier == identifier }) else { return nil }
            self = action
        }
    }

    public let inventoryItemId: Int
    public let genmojiId: String?

    public init?(userInfo: [AnyHashable: Any]) {
        guard let inventoryItemId = userInfo["inventoryItemId"] as? Int else { return nil }
        self.inventoryItemId = inventoryItemId
        genmojiId = userInfo["genmojiId"] as? String
    }

    /// `suggestions` are the places the server thinks the food would last longer, in its own order.
    public static func category(status: InventoryItemStatus, suggestions: [String]) -> String {
        "FOOD_EXPIRING_\(status.rawValue)_\(suggestions.joined(separator: "_"))"
    }
}
