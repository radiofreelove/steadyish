import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// A versioned backup of everything the reader saved or typed on this device.
struct PersonalStateBackup: Equatable, Sendable, Codable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let personal: PersonalState

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case personal
    }

    init(schemaVersion: Int = Self.currentSchemaVersion, personal: PersonalState) {
        self.schemaVersion = schemaVersion
        self.personal = personal
    }
}

/// JSON file wrapper used to export a local backup with SwiftUI `.fileExporter`.
struct PersonalStateBackupDocument: FileDocument, Sendable {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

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

    enum BackupError: Error, Equatable, Sendable {
        case invalidFormat
        case unsupportedSchemaVersion(Int)
    }

    private static let backupKeys: Set<String> = ["schema_version", "personal"]
    private static let personalKeys: Set<String> = [
        "include_kids",
        "saved_lifelines",
        "favorite_resets",
        "read_drops",
        "triage",
        "fill_values",
    ]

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

    func exportData(_ personal: PersonalState) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(PersonalStateBackup(personal: personal))
    }

    func decodeBackup(_ data: Data) throws -> PersonalState {
        let raw: Any
        do {
            raw = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw BackupError.invalidFormat
        }
        guard let object = raw as? [String: Any],
              Set(object.keys) == Self.backupKeys,
              let personalObject = object["personal"] as? [String: Any],
              Set(personalObject.keys).isSubset(of: Self.personalKeys)
        else {
            throw BackupError.invalidFormat
        }

        let backup: PersonalStateBackup
        do {
            backup = try JSONDecoder().decode(PersonalStateBackup.self, from: data)
        } catch {
            throw BackupError.invalidFormat
        }

        guard backup.schemaVersion == PersonalStateBackup.currentSchemaVersion else {
            throw BackupError.unsupportedSchemaVersion(backup.schemaVersion)
        }
        return backup.personal
    }

    func clear() throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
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
