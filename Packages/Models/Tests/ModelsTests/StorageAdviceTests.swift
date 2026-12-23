import Foundation
import Models
import Testing

@Suite("Storage advice")
struct StorageAdviceTests {
    @Test("Open food moves to the next place along, and unopened food gets opened instead", arguments: [
        (InventoryItemStatus.opened, StorageLocation.pantry, StorageLocation?.some(.fridge)),
        (.opened, .fridge, .freezer),
        (.opened, .freezer, .fridge),
        (.unopened, .fridge, nil),
    ])
    func openFoodMovesAlong(status: InventoryItemStatus, place: StorageLocation, next: StorageLocation?) {
        #expect(item(status, in: place).nextStorageLocation == next)
    }

    @Test("Food keeps longer in the first colder place that beats where it is", arguments: [
        ("\"pantry\": 3, \"fridge\": 7, \"freezer\": 90", StorageLocation.pantry, StorageLocation?.some(.fridge)),
        ("\"pantry\": 7, \"fridge\": 7, \"freezer\": 90", .pantry, .freezer),
        ("\"pantry\": 7, \"fridge\": 5", .pantry, nil),
        ("\"fridge\": 7, \"freezer\": 90", .fridge, .freezer),
        ("\"fridge\": 7, \"freezer\": 90", .pantry, nil),
        ("\"pantry\": 300, \"freezer\": 90", .freezer, nil),
    ])
    func foodKeepsLongerSomewhereColder(days: String, place: StorageLocation, longer: StorageLocation?) throws {
        let suggestions = try JSONDecoder().decode(InventorySuggestionsResponse.self, from: Data("""
        {
          "shelfLifeInDays": {"opened": {}, "unopened": {\(days)}},
          "expiryType": "Use By",
          "recommendedStorageLocation": "Fridge"
        }
        """.utf8))
        #expect(suggestions.longerLastingLocation(than: place) == longer)
    }

    @Test("Predictions go by the food itself, then its kind, then everything eaten", arguments: [
        ("\"purchaseCount\": 1, \"medianUsage\": 72.5, \"averageUsage\": 10", 5, "\"medianUsage\": 20", 73),
        ("\"purchaseCount\": 1, \"averageUsage\": 64", 5, "\"medianUsage\": 20", 64),
        ("\"purchaseCount\": 0, \"medianUsage\": 72", 3, "\"medianUsage\": 20", 40),
        ("\"purchaseCount\": 0", 2, "\"medianUsage\": 20", 20),
        ("\"purchaseCount\": 0", 0, "\"averageUsage\": 33.4", 33),
        ("\"purchaseCount\": 0", 0, "\"medianUsage\": null", 50),
    ])
    func predictionsGoByTheFoodItself(product: String, categoryPurchases: Int, baseline: String, usage: Int) throws {
        let predictions = try JSONDecoder().decode(InventoryPredictionsResponse.self, from: Data("""
        {
          "productHistory": {\(product), "consumedCount": 0, "usagePercentages": []},
          "categoryHistory": {"purchaseCount": \(categoryPurchases), "medianUsage": 40},
          "userBaseline": {\(baseline), "totalItemsCount": 0}
        }
        """.utf8))
        #expect(predictions.usagePercentageFromHistory == usage)
    }

    private func item(_ status: InventoryItemStatus, in place: StorageLocation) -> InventoryItem {
        InventoryItem(
            id: 1,
            createdAt: .now,
            updatedAt: .now,
            status: status,
            storageLocation: place,
            consumptionPrediction: 80,
            consumptionPredictionChangedAt: nil,
            expiryDate: .now,
            expiryType: .UseBy,
            product: Product(
                id: 1,
                name: "Milk",
                unit: nil,
                brand: .tesco,
                barcode: nil,
                amount: nil,
                category: CategoryDetails(icon: "milk", id: 1, name: "Milk", pathDisplay: "Milk", expiryType: .UseBy)))
    }
}
