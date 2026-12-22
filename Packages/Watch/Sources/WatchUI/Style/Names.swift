import Models

public nonisolated extension Product {
    /// "Tesco • 2 pints"
    var watchDetail: String {
        [brand.name, amountUnitFormatted ?? ""].filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

public nonisolated extension ShoppingItem {
    var watchName: String {
        product?.displayName ?? title ?? "Item"
    }

    /// For tiles, widgets and watch faces, where a full product name can't fit.
    var shortName: String {
        product?.category.name ?? title ?? "Item"
    }

    var watchDetail: String {
        product?.watchDetail ?? ""
    }
}
