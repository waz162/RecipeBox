import Foundation

/// The App Group "inbox" the share extension drops URLs into. The main app
/// checks it on launch and whenever it becomes active, and opens the import
/// flow prefilled with whatever it finds.
enum SharedImportInbox {
    static let appGroupID = "group.com.recipebox.app"
    private static let pendingKey = "pendingImportURL"

    /// Read-and-clear the pending shared URL, if any.
    static func take() -> String? {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let value = defaults.string(forKey: pendingKey)?.nilIfBlank else {
            return nil
        }
        defaults.removeObject(forKey: pendingKey)
        return value
    }
}
