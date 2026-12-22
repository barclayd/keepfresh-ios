import Extensions
import Models
import SwiftUI
import UserNotifications
import WatchKitchen

/// The card inside a notification about food that needs eating. watchOS adds its buttons underneath.
public struct ExpiryNotificationView: View {
    private let item: InventoryItem?
    private let title: String
    private let message: String
    private let picture: CGImage?
    private let date: Date

    public init(_ content: UNNotificationContent, in file: KitchenFile = .shared(), on date: Date = Date()) {
        let notification = ExpiryNotification(userInfo: content.userInfo)
        item = notification.flatMap { file.load().item($0.inventoryItemId) }
        title = content.title
        message = content.body
        self.date = date

        let icon = item?.product.category.icon ?? notification?.genmojiId
        picture = content.attachments.first.flatMap(Self.picture)
            ?? icon.flatMap { GroceryPictures.saved($0, in: file.folder, maxPixels: Self.maxPicturePixels) }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let item {
                let left = item.expiryDate.time(.until, from: date)

                HStack(spacing: 8) {
                    image
                    TimeLeftLabel(left, numberSize: 30)
                        .foregroundStyle(item.consumptionUrgency(on: date).watchColor)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(left.spoken)

                text(title: item.product.displayName, detail: detail(for: item, left: left))
            } else {
                image
                text(title: title, detail: message)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, -10)
        .padding(.bottom, -6)
        .background {
            // Keeps the text readable when a bright watch face shows through.
            Color.black.opacity(0.45).ignoresSafeArea()
        }
        .accessibilityElement(children: .combine)
    }

    /// The sizes watchOS uses in its own notifications.
    private func text(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.headline).lineLimit(2)
            Text(detail).font(.subheadline)
        }
    }

    /// "Thursday · Fridge". The day goes without saying when it's today.
    private func detail(for item: InventoryItem, left: RelativeTime) -> String {
        let place = item.storageLocation.rawValue
        guard left.amount != 0 else { return place }

        let isThisWeek = abs(left.totalDays) < 7
        let day = item.expiryDate.formatted(isThisWeek ? .dateTime.weekday(.wide) : .dateTime.day().month())
        return "\(day) · \(place)"
    }

    @ViewBuilder
    private var image: some View {
        if let picture {
            Image(decorative: picture, scale: 2)
                .resizable()
                .scaledToFit()
                .frame(width: Self.pictureSize, height: Self.pictureSize)
        }
    }

    private static let pictureSize: CGFloat = 44
    private static let maxPicturePixels = 96

    /// Whatever the iPhone attached. It belongs to the system, so it has to be asked for.
    private static func picture(from attachment: UNNotificationAttachment) -> CGImage? {
        let isScoped = attachment.url.startAccessingSecurityScopedResource()
        defer { if isScoped { attachment.url.stopAccessingSecurityScopedResource() } }
        return GroceryPictures.picture(at: attachment.url, maxPixels: maxPicturePixels)
    }
}
