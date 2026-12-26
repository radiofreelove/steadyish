import Foundation

/// Keeps what the reader saved or typed on this device.
///
/// The file can only be read while the device is unlocked, and its folder is
/// left out of backups. Deleting the app deletes it.
struct LocalStore: Sendable {
    enum Loaded: Equatable, Sendable {
        case empty
        case found(PersonalState)
        /// The file is there, but the device has not been unlocked yet.
        case locked
    }

    var folder = URL.applicationSupportDirectory.appending(path: "Steadyish")

    var file: URL { folder.appending(path: "personal_state_v1.json") }

    func load() -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path) else { return .empty }
        guard let data = try? Data(contentsOf: file) else { return .locked }
        return (try? JSONDecoder().decode(PersonalState.self, from: data)).map(Loaded.found) ?? .empty
    }

    func save(_ personal: PersonalState) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var folder = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(personal)
            .write(to: file, options: [.atomic, .completeFileProtection])
    }
}

/// Keeps the newest verified edition watermark so cache eviction cannot roll it back.
///
/// Holds only a public timestamp and SHA-256 digest, left out of backups and
/// readable after the first unlock.
struct WatermarkStore: Sendable {
    var folder = URL.applicationSupportDirectory.appending(path: "Steadyish")

    var file: URL { folder.appending(path: "edition_watermark_v1.json") }

    func load() -> Watermark? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Watermark.self, from: data)
    }

    func save(_ watermark: Watermark) throws {
        if let existing = load() {
            if existing.publishedAt > watermark.publishedAt { return }
            if existing.publishedAt == watermark.publishedAt,
               existing == watermark || !existing.payloadSHA256.isEmpty {
                return
            }
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var folder = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try JSONEncoder().encode(watermark)
            .write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var file = file
        try file.setResourceValues(values)
    }
}

/// Keeps palette, text size and thumb side. None of it is personal.
struct ComfortStore {
    private static let key = "comfort_settings_v1"

    var defaults = UserDefaults.standard

    func load() -> ComfortSettings {
        guard let data = defaults.data(forKey: Self.key) else { return ComfortSettings() }
        return (try? JSONDecoder().decode(ComfortSettings.self, from: data)) ?? ComfortSettings()
    }

    func save(_ comfort: ComfortSettings) {
        defaults.set(try? JSONEncoder().encode(comfort), forKey: Self.key)
    }
}
