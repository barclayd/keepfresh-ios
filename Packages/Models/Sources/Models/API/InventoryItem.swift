import DesignSystem
import Extensions
import SwiftUI

public enum InventoryItemStatus: String, Codable, Identifiable, CaseIterable, Sendable {
    public var id: Self { self }

    case opened
    case discarded
    case consumed
    case unopened
}

public extension InventoryItemStatus {
    init(from productStatus: ProductSearchItemStatus) {
        switch productStatus {
        case .opened:
            self = .opened
        case .unopened:
            self = .unopened
        }
    }
}

public struct UpdateInventoryItemRequest: Codable, Sendable {
    public let status: InventoryItemStatus?
    public let storageLocation: StorageLocation?
    public let percentageRemaining: Int?
    public let consumptionPredictionChangedAt: Date?
    public let expiryDate: Date?

    public init(
        status: InventoryItemStatus? = nil,
        storageLocation: StorageLocation? = nil,
        percentageRemaining: Double?,
        consumptionPredictionChangedAt: Date? = nil,
        expiryDate: Date? = nil)
    {
        self.storageLocation = storageLocation
        self.status = status
        self.percentageRemaining = percentageRemaining.map { Int($0) }
        self.consumptionPredictionChangedAt = consumptionPredictionChangedAt
        self.expiryDate = expiryDate
    }
}

public struct AddInventoryItemRequest: Codable, Sendable {
    public let item: InventoryItem
    public let productId: Int
    public let quantity: Int

    public init(item: InventoryItem, productId: Int, quantity: Int) {
        self.item = item
        self.productId = productId
        self.quantity = quantity
    }

    public struct InventoryItem: Codable, Sendable {
        public let expiryDate: Date
        public let storageLocation: StorageLocation
        public let status: ProductSearchItemStatus
        public let expiryType: ExpiryType
        public let consumptionPrediction: Int?
        public let consumptionPredictionChangedAt: Date?

        public init(
            expiryDate: Date,
            storageLocation: StorageLocation,
            status: ProductSearchItemStatus,
            expiryType: ExpiryType,
            consumptionPrediction: Int?,
            consumptionPredictionChangedAt: Date?)
        {
            self.expiryDate = expiryDate
            self.storageLocation = storageLocation
            self.status = status
            self.expiryType = expiryType
            self.consumptionPrediction = consumptionPrediction
            self.consumptionPredictionChangedAt = consumptionPredictionChangedAt
        }
    }

    public struct ProductData: Codable, Sendable {
        public let id: Int
        public let name: String
        public let brand: String
        public let expiryType: ExpiryType
        public let storageLocation: StorageLocation
        public let barcode: String?
        public let unit: String?
        public let amount: Double?
        public let categoryId: Int

        public init(
            id: Int,
            name: String,
            brand: String,
            expiryType: ExpiryType,
            storageLocation: StorageLocation,
            barcode: String?,
            unit: String?,
            amount: Double?,
            categoryId: Int)
        {
            self.id = id
            self.name = name
            self.brand = brand
            self.expiryType = expiryType
            self.storageLocation = storageLocation
            self.barcode = barcode
            self.unit = unit
            self.amount = amount
            self.categoryId = categoryId
        }
    }
}

public struct AddInventoryItemResponse: Codable, Sendable {
    public let inventoryItemId: Int?
    public let inventoryItemIds: [Int]?

    public init(inventoryItemId: Int?, inventoryItemIds: [Int]? = nil) {
        self.inventoryItemId = inventoryItemId
        self.inventoryItemIds = inventoryItemIds
    }
}

public struct TileColor {
    public let foreground: Color
    public let background: Color
    public let ai: Color
}

public enum ConsumptionUrgency: String, CaseIterable {
    case critical
    case attention
    case good

    public var tileColor: TileColor {
        switch self {
        case .critical:
            TileColor(foreground: .red800, background: .red200, ai: .yellow700)
        case .attention:
            TileColor(foreground: .yellow700, background: .yellow100, ai: .yellow600)
        case .good:
            TileColor(foreground: .green600, background: .green300, ai: .yellow500)
        }
    }
}

public struct InventoryItem: Codable, Sendable, Identifiable, Hashable {
    public init(
        id: Int,
        createdAt: Date,
        updatedAt: Date,
        openedAt: Date? = nil,
        status: InventoryItemStatus,
        storageLocation: StorageLocation,
        consumptionPrediction: Int,
        consumptionPredictionChangedAt: Date?,
        expiryDate: Date,
        expiryType: ExpiryType,
        product: Product)
    {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.openedAt = openedAt
        self.status = status
        self.storageLocation = storageLocation
        self.consumptionPrediction = consumptionPrediction
        self.consumptionPredictionChangedAt = consumptionPredictionChangedAt
        self.expiryDate = expiryDate
        self.expiryType = expiryType
        self.product = product
    }

    public var id: Int
    public let createdAt: Date
    public var updatedAt: Date
    public var openedAt: Date?
    public var status: InventoryItemStatus
    public var storageLocation: StorageLocation
    public let consumptionPrediction: Int
    public let consumptionPredictionChangedAt: Date?
    public var expiryDate: Date
    public let expiryType: ExpiryType
    public let product: Product
}

public extension InventoryItem {
    init(
        from request: AddInventoryItemRequest,
        productSearchResult: ProductSearchResultItemResponse,
        category: ProductSearchItemCategory,
        id: Int,
        icon: String,
        createdAt: Date = Date())
    {
        self.id = id
        self.createdAt = createdAt
        updatedAt = createdAt
        openedAt = nil
        status = InventoryItemStatus(from: request.item.status)
        storageLocation = request.item.storageLocation
        expiryDate = request.item.expiryDate
        expiryType = request.item.expiryType
        product = Product(
            id: productSearchResult.id,
            name: productSearchResult.name,
            unit: productSearchResult.unit,
            brand: productSearchResult.brand,
            barcode: nil,
            amount: productSearchResult.amount,
            category: CategoryDetails(
                icon: icon,
                id: category.id,
                name: category.name,
                pathDisplay: category.path,
                expiryType: request.item.expiryType))
        consumptionPrediction = 100
        consumptionPredictionChangedAt = Date()
    }
}

public extension InventoryItem {
    var consumptionUrgency: ConsumptionUrgency {
        consumptionUrgency(on: Date())
    }

    /// Takes a date so widgets can work out tomorrow's colours today.
    func consumptionUrgency(on date: Date) -> ConsumptionUrgency {
        let days = expiryDate.time(.until, from: date).totalDays
        let prediction = consumptionPrediction

        if days <= 0 { return .critical }
        if days == 1, prediction < 60 { return .critical }

        if days <= 7 {
            if prediction < 35 { return .critical }
            if prediction < 65 || days <= 3 { return .attention }
            return .good
        }

        if prediction < 30 { return .attention }
        return .good
    }

    var progress: Double {
        progress(on: Date())
    }

    func progress(on date: Date) -> Double {
        let daysUntilExpiry = expiryDate.time(.until, from: date).totalDays

        let daysToExpiryWhenFirstAdded = expiryDate.time(.until, from: createdAt).totalDays

        guard daysToExpiryWhenFirstAdded > 0 else { return 1.0 }

        let progress = Double(daysUntilExpiry) / Double(daysToExpiryWhenFirstAdded)
        return min(max(progress, 0.0), 1.0)
    }
}

public struct Product: Codable, Sendable, Hashable, Identifiable {
    public init(
        id: Int,
        name: String,
        unit: String?,
        brand: Brand,
        barcode: String?,
        amount: Double?,
        category: CategoryDetails)
    {
        self.id = id
        self.name = name
        self.unit = unit
        self.barcode = barcode
        self.brand = brand
        self.amount = amount
        self.category = category
    }

    public let id: Int
    public let name: String
    public let unit: String?
    public let barcode: String?
    public let brand: Brand
    public let amount: Double?
    public let category: CategoryDetails

    public var amountUnitFormatted: String? {
        guard let unit else { return nil }

        guard unit != "unit" else { return nil }

        guard let amount else { return unit }

        let formattedUnit = unit == "l" ? "L" : unit

        return "\(String(format: "%.0f", amount))\(formattedUnit)"
    }
}

public struct CategoryDetails: Codable, Sendable, Hashable {
    public init(icon: String, id: Int, name: String, pathDisplay: String, expiryType: ExpiryType) {
        self.id = id
        self.icon = icon
        self.name = name
        self.pathDisplay = pathDisplay
        self.expiryType = expiryType
    }

    public let icon: String
    public let id: Int
    public let name: String
    public let pathDisplay: String
    public let expiryType: ExpiryType
}

public enum Brand: Codable, Equatable, Hashable, Sendable {
    case tesco
    case sainsburys
    case marksAndSpencer
    case coop
    case lidl
    case aldi
    case morrisons
    case asda
    case unknown(String)

    private static let brandData: [(Brand, String, Color)] = [
        (.tesco, "Tesco", .brandTesco),
        (.sainsburys, "Sainsbury's", .brandSainsburys),
        (.marksAndSpencer, "Marks & Spencer", .brandMarksAndSpencer),
        (.coop, "Co-op", .brandCoop),
        (.lidl, "Lidl", .brandLidl),
        (.aldi, "Aldi", .brandAldi),
        (.morrisons, "Morrisons", .brandMorrisons),
        (.asda, "Asda", .brandAsda),
    ]

    private static let knownBrands: [String: Brand] = Dictionary(uniqueKeysWithValues: brandData.map { ($0.1, $0.0) })

    private static let brandColors: [Brand: Color] = Dictionary(uniqueKeysWithValues: brandData.map { ($0.0, $0.2) })

    private static let brandNames: [Brand: String] = Dictionary(uniqueKeysWithValues: brandData.map { ($0.0, $0.1) })

    public var name: String {
        Self.brandNames[self] ?? {
            if case let .unknown(name) = self { return name }
            return "Unknown"
        }()
    }

    public var shortName: String {
        self == .marksAndSpencer ? "M&S" : name
    }

    public var color: Color {
        Self.brandColors[self] ?? .blue700
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let brandString = try container.decode(String.self)

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("m&s") {
            self = .marksAndSpencer
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("marks and spencer") {
            self = .marksAndSpencer
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("marks & spencer") {
            self = .marksAndSpencer
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("sainsbury") {
            self = .sainsburys
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("aldi") {
            self = .aldi
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("lidl") {
            self = .lidl
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("tesco") {
            self = .tesco
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("co-op") {
            self = .coop
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("coop") {
            self = .coop
            return
        }

        if brandString.lowercased().replacingOccurrences(of: "'", with: "").contains("morrison") {
            self = .morrisons
            return
        }

        self = Self.knownBrands[brandString] ?? .unknown(brandString)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}

public extension Brand {
    init(from brandString: String) {
        self = Self.knownBrands[brandString] ?? .unknown(brandString)
    }
}

public extension Brand {
    var parentBrand: Brand? {
        guard case let .unknown(brandName) = self else { return nil }

        guard let parentName = SubBrandMapper.shared.parentBrand(for: brandName) else {
            return nil
        }

        return Brand(from: parentName.capitalized)
    }

    var logoBrand: Brand? {
        if let parent = parentBrand {
            return parent
        }
        if case .unknown = self {
            return nil
        }
        return self
    }

    var logoAssetName: String? {
        guard let brand = logoBrand else { return nil }

        switch brand {
        case .aldi: return "aldi"
        case .asda: return "asda"
        case .coop: return "coop"
        case .lidl: return "lidl"
        case .marksAndSpencer: return "marks-and-spencer"
        case .morrisons: return "morrisons"
        case .sainsburys: return "sainsburys"
        case .tesco: return "tesco"
        default: return nil
        }
    }

    var hasRoundedLogo: Bool {
        guard let brand = logoBrand else { return false }
        return ![.tesco, .lidl].contains(brand)
    }
}

public protocol Prediction {
    var purchaseCount: Int { get }
    var averageUsage: Double? { get }
    var medianUsage: Double? { get }
    var standardDeviation: Double? { get }
    var averageDaysToConsumeOrDiscarded: Double? { get }
    var medianDaysToConsumeOrDiscarded: Double? { get }
}

public struct InventoryPredictionsResponse: Codable, Sendable {
    public let productHistory: ProductHistory
    public let categoryHistory: CategoryHistory
    public let userBaseline: UserBaseline

    public struct ProductHistory: Codable, Sendable, Prediction {
        public let purchaseCount: Int
        public let consumedCount: Int
        public let usagePercentages: [Int]
        public let averageUsage: Double?
        public let medianUsage: Double?
        public let standardDeviation: Double?
        public let averageDaysToConsumeOrDiscarded: Double?
        public let medianDaysToConsumeOrDiscarded: Double?
    }

    public struct CategoryHistory: Codable, Sendable, Prediction {
        public let purchaseCount: Int
        public let averageUsage: Double?
        public let medianUsage: Double?
        public let standardDeviation: Double?
        public let averageDaysToConsumeOrDiscarded: Double?
        public let medianDaysToConsumeOrDiscarded: Double?
    }

    public struct UserBaseline: Codable, Sendable {
        public let averageUsage: Double?
        public let medianUsage: Double?
        public let totalItemsCount: Int
        public let averageDaysToConsumeOrDiscarded: Double?
        public let medianDaysToConsumeOrDiscarded: Double?
    }
}

public struct InventoryPreviewAndSuggestionsResponse: Codable, Sendable {
    public let predictions: InventoryPredictionsResponse
    public let suggestions: InventorySuggestionsResponse
}

// MARK: - Mock Data

public extension InventoryItem {
    static var mock: InventoryItem {
        mock(id: 1)
    }

    static func mock(id: Int) -> InventoryItem {
        InventoryItem(
            id: id,
            createdAt: Date().addingTimeInterval(86400 * 30),
            updatedAt: Date(),
            openedAt: nil,
            status: .unopened,
            storageLocation: .fridge,
            consumptionPrediction: 85,
            consumptionPredictionChangedAt: Date(),
            expiryDate: Date().addingTimeInterval(86400 * 30),
            expiryType: .BestBefore,
            product: Product(
                id: id,
                name: "Sample Product",
                unit: "g",
                brand: .tesco,
                barcode: nil,
                amount: 500,
                category: CategoryDetails(
                    icon: "chicken",
                    id: 1,
                    name: "Vegetables",
                    pathDisplay: "Food > Vegetables", expiryType: .BestBefore)))
    }

    static func mocks(count: Int) -> [InventoryItem] {
        (1...count).map { mock(id: $0) }
    }
}
