import Extensions
import Foundation
import Models

public nonisolated extension RelativeTime {
    /// "1", "6", "3m", or "-2" when it went off two days ago.
    var shortLabel: String {
        unit == .day ? totalDays.formatted() : "\(amount)\(unit.rawValue.prefix(1))"
    }

    /// The big number's caption, such as "days left" or "months left".
    var caption: String {
        totalDays < 0 ? "\(unitLabel) expired" : "\(unitLabel) left"
    }

    /// "6 days", "3 months", "Today" or "Expired".
    var plainLabel: String {
        if totalDays < 0 { "Expired" } else if amount == 0 { "Today" } else { "\(amount) \(unitLabel)" }
    }

    /// Reads well out loud: "6 days left", "Use today", "2 days expired".
    var spoken: String {
        amount == 0 ? "Use today" : "\(abs(amount)) \(caption)"
    }

    private var unitLabel: String {
        abs(amount) == 1 ? unit.rawValue : "\(unit.rawValue)s"
    }
}

public nonisolated extension InventoryItem {
    /// How much of the ring to fill: full when it's just been put away, nearly empty on its last day.
    func timeLeft(on date: Date = Date()) -> Double {
        guard expiryDate.time(.until, from: date).totalDays > 0 else { return 0 }
        return min(max(progress(on: date), 0.04), 1)
    }
}
