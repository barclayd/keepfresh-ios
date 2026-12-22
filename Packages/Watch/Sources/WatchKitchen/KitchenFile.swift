import Foundation

/// Reads and writes the kitchen where the app and its widgets can both reach it.
///
/// Only the app saves the kitchen. A widget runs in its own process, so if both wrote the whole
/// file one could undo the other. Instead a widget leaves a small note of what was ticked off, and
/// the app picks it up.
public struct KitchenFile: Sendable {
    public static let appGroup = "group.dev.danbarclay.keepfresh"

    /// Something ticked off from a widget that the app hasn't seen yet.
    struct Tick: Codable, Sendable {
        let id: Int
        let date: Date
    }

    public let folder: URL

    private var url: URL {
        folder.appending(path: "watch-kitchen.json")
    }

    private var ticksFolder: URL {
        folder.appending(path: "Ticks", directoryHint: .isDirectory)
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

    /// The kitchen as a widget should show it, ticks included.
    public func load() -> Kitchen {
        var kitchen = (try? read()) ?? Kitchen()
        kitchen.apply(ticks())
        return kitchen
    }

    /// Throws when there is a kitchen but it can't be opened, such as before the watch is first unlocked
    /// after a restart, so nobody mistakes that for an empty one and saves over it.
    func read() throws -> Kitchen {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return Kitchen()
        }
        return (try? JSONDecoder().decode(Kitchen.self, from: data)) ?? Kitchen()
    }

    /// False if the kitchen couldn't be saved.
    func save(_ kitchen: Kitchen) -> Bool {
        write(kitchen, to: url)
    }

    // MARK: Ticks

    /// Puts something in the basket from a widget.
    public func addTick(id: Int, at date: Date = Date()) {
        _ = write(Tick(id: id, date: date), to: url(forTick: id))
    }

    func ticks() -> [Tick] {
        let urls = try? FileManager.default.contentsOfDirectory(at: ticksFolder, includingPropertiesForKeys: nil)
        return (urls ?? [])
            .compactMap { try? JSONDecoder().decode(Tick.self, from: Data(contentsOf: $0)) }
            .sorted { $0.date < $1.date }
    }

    func remove(_ ticks: [Tick]) {
        for tick in ticks {
            try? FileManager.default.removeItem(at: url(forTick: tick.id))
        }
    }

    private func url(forTick id: Int) -> URL {
        ticksFolder.appending(path: "\(id).json")
    }

    private func write(_ value: some Encodable, to url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
