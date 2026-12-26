import Foundation
import Testing

@testable import Steadyish

@Suite("What stays on the device")
struct LocalStoreTests {
    let folder: ScratchFolder
    let store: LocalStore

    init() throws {
        folder = try ScratchFolder()
        store = LocalStore(folder: folder.url.appending(path: "Steadyish"))
    }

    private var sample: PersonalState {
        var state = AppState()
        state.apply(.toggleSavedLifeline("dollar-for"))
        state.apply(.editUrgent(slot: 0, text: "Refill the pharmacy order"))
        state.apply(.setFillValue(.name, "Dana"))
        return state.personal
    }

    @Test("comes back the way it was saved")
    func roundTrip() throws {
        #expect(store.load() == .empty)
        try store.save(sample)
        #expect(store.load() == .found(sample))
    }

    @Test("a file that cannot be read yet is not mistaken for an empty one")
    func lockedFile() throws {
        // A folder in its place exists and cannot be read, like a locked file.
        try FileManager.default.createDirectory(at: store.file, withIntermediateDirectories: true)
        #expect(store.load() == .locked)
    }

    @Test("a damaged file starts over")
    func damagedFile() throws {
        try store.save(sample)
        try Data("{ nonsense".utf8).write(to: store.file)
        #expect(store.load() == .empty)
    }

    @Test("is left out of backups")
    func backup() throws {
        try store.save(sample)
        let values = try store.folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test("exports and decodes a versioned backup")
    func backupRoundTrip() throws {
        let data = try store.exportData(sample)
        let raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(raw["schema_version"] as? Int == PersonalStateBackup.currentSchemaVersion)
        #expect(try store.decodeBackup(data) == sample)
    }

    @Test(
        "rejects malformed or unrelated backup files",
        arguments: [
            "{ nonsense",
            "[]",
            "{\"hello\":\"world\"}",
            "{\"schema_version\":1}",
            "{\"personal\":{}}",
            "{\"schema_version\":1,\"personal\":{},\"extra\":true}",
            "{\"schema_version\":\"1\",\"personal\":{}}",
            "{\"schema_version\":true,\"personal\":{}}",
            "{\"schema_version\":1,\"personal\":[]}",
            "{\"schema_version\":1,\"personal\":{\"unrelated\":true}}",
        ]
    )
    func rejectsMalformedBackup(_ json: String) {
        #expect(throws: LocalStore.BackupError.invalidFormat) {
            try store.decodeBackup(Data(json.utf8))
        }
    }

    @Test("rejects unsupported backup schema versions", arguments: [0, 2, 99])
    func rejectsUnsupportedVersion(_ version: Int) {
        let json = "{\"schema_version\":\(version),\"personal\":{}}"
        #expect(throws: LocalStore.BackupError.unsupportedSchemaVersion(version)) {
            try store.decodeBackup(Data(json.utf8))
        }
    }

    @Test("clears the saved file cleanly without failing when already missing")
    func clearsFile() throws {
        // Clearing when nothing exists yet should not throw.
        try store.clear()
        #expect(!FileManager.default.fileExists(atPath: store.file.path))

        try store.save(sample)
        #expect(FileManager.default.fileExists(atPath: store.file.path))
        try store.clear()
        #expect(!FileManager.default.fileExists(atPath: store.file.path))
        #expect(store.load() == .empty)

        let values = try store.folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test("comfort settings survive a restart")
    func comfort() throws {
        let name = "steadyish-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ComfortStore(defaults: defaults)
        #expect(store.load() == ComfortSettings())
        let chosen = ComfortSettings(palette: .evening, scaleMilli: 1200, thumbSide: .left)
        store.save(chosen)
        #expect(ComfortStore(defaults: defaults).load() == chosen)
    }
}
