import Extensions
import Models
import SwiftUI

/// Colours for the watch, which is always dark. The iPhone's palette is built for light backgrounds.
public nonisolated extension Color {
    static let watchBlue = Color(watch: 0x2F85E2)
    static let watchRow = Color(watch: 0x1B242D)
    static let watchButton = Color(watch: 0x263341)
    static let watchScreen = Color(watch: 0x10171E)
    static let watchSecondary = Color(watch: 0xB2BFCE)
    static let watchHairline = Color.white.opacity(0.13)

    static let watchGreen = Color(watch: 0x4CAF50)
    static let watchGood = Color(watch: 0x7EDB84)
    static let watchAttention = Color(watch: 0xFFCB57)
    static let watchCritical = Color(watch: 0xFF6F59)
    static let watchWaste = Color(watch: 0xFF8E7C)
    static let watchSparkle = Color(watch: 0xE5C35A)
    static let watchStruckOut = Color(watch: 0x8FA0B2)

    static let watchDone = Color(watch: 0xCFF6D1)
    /// Swipe buttons always have a white symbol, so theirs is darker.
    static let watchSwipeDone = Color(watch: 0x2E7D32)
    static let watchDoneText = Color(watch: 0x0B3A10)
    static let watchDiscard = Color(watch: 0xF6D1D1)
    static let watchDiscardText = Color(watch: 0x2A1212)
    static let watchOpen = Color(watch: 0x90C9FF)
    static let watchOpenText = Color(watch: 0x0B2238)
    static let watchAdded = Color(watch: 0x1F3A25)

    static let watchPantry = Color(watch: 0xE9C092)
    static let watchFridge = Color(watch: 0x90C9FF)
    static let watchFreezer = Color(watch: 0xB7E0FF)
    static let watchOther = Color(watch: 0xCBD5E1)

    init(watch hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

public nonisolated extension ConsumptionUrgency {
    var watchColor: Color {
        switch self {
        case .critical: .watchCritical
        case .attention: .watchAttention
        case .good: .watchGood
        }
    }
}

public nonisolated extension StorageLocation {
    var watchColor: Color {
        switch self {
        case .pantry: .watchPantry
        case .fridge: .watchFridge
        case .freezer: .watchFreezer
        }
    }
}

/// Things with no place, such as kitchen roll, are bought but not kept track of.
public nonisolated extension StorageLocation? {
    var watchColor: Color {
        self?.watchColor ?? .watchOther
    }

    var watchTitle: String {
        self?.rawValue ?? "Other"
    }

    var watchIcon: String {
        self?.icon ?? "bag"
    }
}

nonisolated extension ConsumptionUrgency {
    /// For a date still being chosen, going by the days alone.
    init(expiringOn date: Date, now: Date = Date()) {
        switch date.time(.until, from: now).totalDays {
        case ...0: self = .critical
        case 1...3: self = .attention
        default: self = .good
        }
    }
}
