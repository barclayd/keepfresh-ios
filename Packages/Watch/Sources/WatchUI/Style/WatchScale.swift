import SwiftUI
import WatchKit

/// Pictures, big numbers and rings are drawn for a 46mm watch and scaled to the one being worn.
enum WatchScale {
    static let designWidth: CGFloat = 208

    @MainActor static let screenWidth = WKInterfaceDevice.current().screenBounds.width
    @MainActor static let current = screenWidth / designWidth
}

extension Int {
    @MainActor var scaled: CGFloat { CGFloat(self) * WatchScale.current }
}

extension CGFloat {
    @MainActor var scaled: CGFloat { self * WatchScale.current }
}
