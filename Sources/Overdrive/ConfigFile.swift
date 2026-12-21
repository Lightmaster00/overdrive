import AppKit
import UniformTypeIdentifiers

/// Overdrive's settings as a file, to move them to another Mac or keep a copy:
/// which tools are on, their options, the shortcuts and the app shortcuts.
enum ConfigFile {
    static let fileExtension = "overdrive"
    static let prefixes = ["tool.", "option.", "shortcut."]
    static let keys: Set<String> = ["shortcuts.playSound", "updates.autoCheck"]

    static func isOurs(_ key: String) -> Bool { keys.contains(key) || prefixes.contains { key.hasPrefix($0) } }

    /// Only the values a setting can hold: a yes/no or number, a text, a list of texts.
    static func isValidValue(_ value: Any) -> Bool {
        value is NSNumber || value is String || (value as? [Any])?.allSatisfy { $0 is String } == true
    }

    static func export(from defaults: UserDefaults) throws -> Data {
        let settings = defaults.dictionaryRepresentation().filter { isOurs($0.key) && isValidValue($0.value) }
        let file: [String: Any] = ["app": "Overdrive", "version": 1, "settings": settings]
        return try PropertyListSerialization.data(fromPropertyList: file, format: .xml, options: 0)
    }

    /// The settings of a file; anything else in it is left out. A file that is not one throws.
    static func read(_ data: Data) throws -> [String: Any] {
        guard let file = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              file["app"] as? String == "Overdrive", let settings = file["settings"] as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return settings.filter { isOurs($0.key) && isValidValue($0.value) }
    }

    /// Replaces the current settings with those of the file.
    static func apply(_ settings: [String: Any], to defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where isOurs(key) { defaults.removeObject(forKey: key) }
        for (key, value) in settings { defaults.set(value, forKey: key) }
    }

    // MARK: Panels

    @MainActor
    static func exportWithPanel() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Overdrive.\(fileExtension)"
        panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .propertyList]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try export(from: .standard).write(to: url, options: .atomic) } catch { fail(error) }
    }

    @MainActor
    static func importWithPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .propertyList, .propertyList]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let settings = try read(Data(contentsOf: url))
            apply(settings, to: .standard)
            ToolManager.shared.reloadFromPrefs()
            feedback("square.and.arrow.down", S.configImported)
        } catch { fail(error) }
    }

    @MainActor
    private static func fail(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = S.configError
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
