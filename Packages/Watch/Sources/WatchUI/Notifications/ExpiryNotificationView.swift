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
        if let item {
            let left = item.expiryDate.time(.until, from: date)
            let urgency = item.consumptionUrgency(on: date)

            ItemCard(
                name: item.product.displayName,
                nameLines: 3,
                left: left,
                color: urgency.watchColor,
                numberSize: 28,
                pictureSize: Self.pictureSize,
                isBranded: false) { image }
                    .modifier(NotificationCard(
                        colors: urgency.cardColors,
                        edge: CardEdge(
                            progress: item.timeLeft(on: date),
                            color: urgency.watchColor,
                            cornerRadius: NotificationCard.cornerRadius)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.product.displayName), \(left.spoken)")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    image.frame(width: 32, height: 32)
                    Text(title).font(.system(.headline, design: .rounded, weight: .bold))
                }
                Text(message).font(.system(.footnote, design: .rounded)).foregroundStyle(Color.watchSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(NotificationCard(colors: .plainCard))
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var image: some View {
        if let picture {
            Image(decorative: picture, scale: 2).resizable().scaledToFit()
        } else {
            AvocadoMark(image: .avocadoMedium).padding(2)
        }
    }

    /// Small watches need the width for the name.
    private static let pictureSize: CGFloat = WatchScale.screenWidth < 170 ? 40 : 48
    private static let maxPicturePixels = 96

    /// Whatever the iPhone attached. It belongs to the system, so it has to be asked for.
    private static func picture(from attachment: UNNotificationAttachment) -> CGImage? {
        let isScoped = attachment.url.startAccessingSecurityScopedResource()
        defer { if isScoped { attachment.url.stopAccessingSecurityScopedResource() } }
        return GroceryPictures.picture(at: attachment.url, maxPixels: maxPicturePixels)
    }
}

/// Fills the panel watchOS puts a notification in, which starts with wide margins and a grey background.
private struct NotificationCard: ViewModifier {
    static let cornerRadius: CGFloat = 20

    let colors: [Color]
    var edge: CardEdge?

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .padding(.vertical, -6)
            .background {
                GeometryReader { panel in
                    let margins = panel.safeAreaInsets

                    // The margins at the sides also cover the gap between the panel and the screen.
                    edge
                        .padding(.top, 1 - margins.top)
                        .padding(.bottom, 1 - margins.bottom)
                        .padding(.horizontal, margins.leading * -0.5)
                }
            }
            .background { CardBackground(colors: colors).ignoresSafeArea() }
    }
}
