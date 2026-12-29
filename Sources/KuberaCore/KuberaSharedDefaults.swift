import Foundation

public enum KuberaSharedDefaults {
    public static let suiteName = "com.maktouch.KuberaWidgets.settings"
    public static let appGroupSuiteName = "group.com.maktouch.KuberaWidgets"
    private static let widgetContainerID = "com.maktouch.KuberaWidgets.WidgetExtension"

    // One instance, so a store can be recognised as the shared suite by identity. UserDefaults is thread-safe but not marked Sendable.
    public nonisolated(unsafe) static let defaults: UserDefaults = UserDefaults(suiteName: suiteName) ?? .standard

    public static var appGroupDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupSuiteName) ?? .standard
    }

    /// Copies the shared preferences file over the widget extension's copy.
    /// Only the shared suite is mirrored: a store built on any other defaults, as the tests do, must never replace the live widget's data.
    public static func mirrorToWidgetContainer(from source: UserDefaults) {
        guard source === defaults else {
            return
        }
        defaults.synchronize()

        let source = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/\(suiteName).plist")
        let targetDirectory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/\(widgetContainerID)/Data/Library/Preferences")
        let target = targetDirectory.appendingPathComponent("\(suiteName).plist")

        guard FileManager.default.fileExists(atPath: source.path) else {
            return
        }

        do {
            try FileManager.default.createDirectory(at: targetDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            try FileManager.default.copyItem(at: source, to: target)
        } catch {
            // Distribution builds should use App Groups; this mirror is only for local signing.
        }
    }
}
