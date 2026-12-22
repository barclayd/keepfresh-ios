import Foundation

// The rules behind what both the iPhone and the watch suggest doing with food.

public extension InventoryItem {
    /// Where the main button moves food that's already open. Unopened food gets opened instead.
    var nextStorageLocation: StorageLocation? {
        guard status == .opened else { return nil }
        return switch storageLocation {
        case .pantry, .freezer: .fridge
        case .fridge: .freezer
        }
    }
}

public extension InventorySuggestionsResponse {
    /// The first place that would keep this kind of food for longer than where it is now.
    func longerLastingLocation(than location: StorageLocation) -> StorageLocation? {
        let shelfLife = shelfLifeInDays.unopened
        guard let current = shelfLife[location] else { return nil }

        let colder: [StorageLocation] = switch location {
        case .pantry: [.fridge, .freezer]
        case .fridge: [.freezer]
        case .freezer: []
        }
        return colder.first { place in shelfLife[place].map { $0 > current } ?? false }
    }
}

public extension InventoryPredictionsResponse {
    /// How much of the food is likely to be eaten, going by past purchases alone.
    var usagePercentageFromHistory: Int {
        let product = productHistory.purchaseCount > 0
            ? productHistory.medianUsage ?? productHistory.averageUsage : nil
        let category = categoryHistory.purchaseCount >= 3
            ? categoryHistory.medianUsage ?? categoryHistory.averageUsage : nil
        let usage = product ?? category ?? userBaseline.medianUsage ?? userBaseline.averageUsage ?? 50

        return Int(usage.rounded())
    }
}
