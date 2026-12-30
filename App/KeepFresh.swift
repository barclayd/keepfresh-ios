import AppIntents
import Authentication
import DesignSystem
import Environment
import Models
import Notifications
import Router
import SharedUI
import SwiftData
import SwiftUI
import UserNotifications

@main
struct KeepFreshApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @State var router: Router = .init()
    @State var inventory: Inventory = .init()
    @State var shopping: Shopping = .init()
    @State var recentlyConsumed: RecentlyConsumed = .init()
    @State var pushNotifications = PushNotifications.shared
    @State var watch = WatchLink.shared
    @State private var hasLoaded = false

    init() {
        FontRegistration.registerFonts()
        WatchLink.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            AppTabRootView()
                .environment(router)
                .environment(inventory)
                .environment(shopping)
                .environment(recentlyConsumed)
                .modelContainer(for: [RecentSearch.self, GenmojiCache.self])
                .task {
                    do {
                        try await Authentication.shared.signInAnonymously()
                    } catch {
                        print("Unable to restore session: \(error)")
                        return
                    }

                    await withTaskGroup(of: Void.self) { group in
                        group.addTask { await inventory.fetchItems() }
                        group.addTask { await shopping.fetchItems() }
                        group.addTask { await recentlyConsumed.fetchItems() }
                    }
                    hasLoaded = true

                    await GenmojiConfettiCache.prefetch(modelContext: modelContext)

                    Task.detached {
                        await SuggestionsCache.shared.load()
                    }
                }
                .preferredColorScheme(.light)
                .onOpenURL { url in
                    guard url.scheme == "keepfresh", url.host == "shopping" else { return }
                    router.selectedTab = .shopping
                    router.popToRoot(for: .shopping)
                    if url.path == "/basket", shopping.hasPendingItems {
                        router.presentedSheet = .basketDetail(.basket)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    if hasLoaded {
                        Task { await fetchAgain() }
                    }
                    guard shopping.shoppingMode == .active else { return }
                    shopping.prepareActivityImages()
                    Task { await ShoppingActivityController.shared.update() }
                }
                .onChange(of: pushNotifications.shouldRefreshInventory) { _, shouldRefresh in
                    guard shouldRefresh, inventory.state != .loading || inventory.state != .loaded else {
                        pushNotifications.shouldRefreshInventory = false
                        return
                    }

                    pushNotifications.shouldRefreshInventory = false

                    Task {
                        await inventory.fetchItems()
                    }
                }
                .onChange(of: watch.kitchenChanges) {
                    Task { await fetchAgain() }
                }
                .onChange(of: shopping.items) { _, items in
                    watch.listChanged(items)
                }
                .onChange(of: pushNotifications.pendingNotification) { _, notification in
                    guard let notification else { return }

                    pushNotifications.pendingNotification = nil

                    router.pendingNotification = notification
                }
                .onChange(of: inventory.state) { _, newState in
                    guard newState == .loaded,
                          let notification = router.pendingNotification
                    else {
                        return
                    }

                    router.pendingNotification = nil

                    guard let item = inventory.items.first(where: { $0.id == notification.inventoryItemId }) else {
                        return
                    }

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        router.selectedTab = .today
                        router.popToRoot(for: .today)

                        if let action = notification.action {
                            switch action {
                            case let .open(date):
                                router.presentedSheet = .openInventoryItemDirect(item, date)
                            case .remove:
                                router.presentedSheet = .removeInventoryItemDirect(item)
                            case let .move(location):
                                router.presentedSheet = .moveInventoryItemDirect(item, location)
                            case .edit:
                                router.presentedSheet = .inventoryItem(item, .edit)
                            }
                        } else {
                            router.presentedSheet = .inventoryItem(item, nil)
                        }
                    }
                }
                .onChange(of: router.pendingNotification) { _, notification in
                    guard let notification,
                          inventory.state == .loaded
                    else {
                        return
                    }

                    router.pendingNotification = nil

                    guard let item = inventory.items.first(where: { $0.id == notification.inventoryItemId }) else {
                        return
                    }

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        router.selectedTab = .today
                        router.popToRoot(for: .today)

                        if let action = notification.action {
                            switch action {
                            case let .open(date):
                                router.presentedSheet = .openInventoryItemDirect(item, date)
                            case .remove:
                                router.presentedSheet = .removeInventoryItemDirect(item)
                            case let .move(location):
                                router.presentedSheet = .moveInventoryItemDirect(item, location)
                            case .edit:
                                router.presentedSheet = .inventoryItem(item, .edit)
                            }
                        } else {
                            router.presentedSheet = .inventoryItem(item, nil)
                        }
                    }
                }
        }
    }

    /// Picks up what was changed on the watch, or by anyone else while the app was closed.
    private func fetchAgain() async {
        async let inventoryFetch: Void = inventory.fetchItems()
        async let shoppingFetch: Void = shopping.fetchItems()
        _ = await (inventoryFetch, shoppingFetch)
    }
}

struct KeepFreshIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [ShoppingActivityIntents.self] }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool
    {
        true
    }

    func application(
        _: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data)
    {
        Task { @MainActor in
            PushNotifications.shared.pushToken = deviceToken
            await PushNotifications.shared.updateSubscription()
        }
    }

    func application(
        _: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void)
    {
        print("Notification received")
        print("userInfo: \(userInfo)")
        completionHandler(.newData)
    }

    func application(
        _: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error)
    {
        print("Failed to register: \(error)")
    }
}
