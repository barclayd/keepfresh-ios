import Foundation
import Models
import RelevanceKit
import WatchKitchen
import WidgetKit

struct KitchenEntry: TimelineEntry, RelevanceEntry {
    let date: Date
    let kitchen: Kitchen

    static func now() -> KitchenEntry {
        KitchenEntry(date: Date(), kitchen: KitchenFile.shared().load())
    }
}

/// Reads the kitchen the watch app last saved, with an entry each midnight so "1 day left" is never a day behind.
struct KitchenTimeline: TimelineProvider {
    private static let daysAhead = 7

    /// When this widget deserves a spot near the top of the Smart Stack.
    let relevantDates: @Sendable (Kitchen) -> [DateInterval]

    func placeholder(in _: Context) -> KitchenEntry {
        KitchenEntry(date: Date(), kitchen: Kitchen())
    }

    func getSnapshot(in _: Context, completion: @escaping (KitchenEntry) -> Void) {
        completion(.now())
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<KitchenEntry>) -> Void) {
        let now = KitchenEntry.now()
        let midnights = (1...Self.daysAhead).compactMap { day in
            Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.startOfDay(for: now.date))
        }
        // The shopping card goes back to the plain list once a shop has clearly been abandoned.
        let shopEnds = now.kitchen.shoppingNowDates.map(\.end).filter { $0 > now.date }
        let entries = [now] + (midnights + shopEnds).sorted().map { KitchenEntry(date: $0, kitchen: now.kitchen) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    func relevance() async -> WidgetRelevance<Void> {
        let kitchen = KitchenFile.shared().load()
        return WidgetRelevance(relevantDates(kitchen).map {
            WidgetRelevanceAttribute(context: .date(interval: $0, kind: .default))
        })
    }
}

extension Kitchen {
    /// From the day before the next thing expires until the end of its last day.
    var useSoonDates: [DateInterval] {
        let calendar = Calendar.current
        let dates = inventory.lazy.compactMap { item -> DateInterval? in
            let lastDay = calendar.startOfDay(for: item.expiryDate)
            guard
                let start = calendar.date(byAdding: .day, value: -1, to: lastDay),
                let end = calendar.date(byAdding: .day, value: 1, to: lastDay)
            else { return nil }
            return DateInterval(start: start, end: end)
        }
        return Array(dates.filter { $0.end > .now }.prefix(3))
    }

    /// While a shop is under way, and not for long after if it was never finished.
    var shoppingNowDates: [DateInterval] {
        guard let shopStartedAt, !leftToBuy.isEmpty else { return [] }
        return [DateInterval(start: shopStartedAt, duration: 2 * 60 * 60)]
    }

    func isShopping(on date: Date) -> Bool {
        shoppingNowDates.contains { $0.start <= date && date < $0.end }
    }
}
