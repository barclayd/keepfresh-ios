import Foundation

/// Reads and writes the kitchen where the app and its widgets can both reach it.
public struct KitchenFile: Sendable {
    public static let appGroup = "group.dev.danbarclay.keepfresh"

    public let folder: URL

    private var url: URL {
        folder.appending(path: "watch-kitchen.json")
    }

    public init(folder: URL) {
        self.folder = folder
    }

    /// The app group's folder, or the app's own if the group isn't set up.
    public static func shared() -> KitchenFile {
        let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? URL.applicationSupportDirectory
        return KitchenFile(folder: folder)
    }

    public func load() -> Kitchen {
        guard let data = try? Data(contentsOf: url), let kitchen = try? JSONDecoder().decode(Kitchen.self, from: data) else {
            return Kitchen()
        }
        return kitchen
    }

    public func save(_ kitchen: Kitchen) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(kitchen).write(to: url, options: .atomic)
    }
}
