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
    func roundTrip() async throws {
        #expect(await store.load() == .empty)
        try await store.save(sample)
        #expect(await store.load() == .found(sample))
    }

    @Test("a file that cannot be read yet is not mistaken for an empty one")
    func lockedFile() async throws {
        // A folder in its place exists and cannot be read, like a locked file.
        try FileManager.default.createDirectory(at: store.file, withIntermediateDirectories: true)
        #expect(await store.load() == .locked)
    }

    @Test("a damaged file starts over")
    func damagedFile() async throws {
        try await store.save(sample)
        try Data("{ nonsense".utf8).write(to: store.file)
        #expect(await store.load() == .empty)
    }

    @Test("is left out of backups")
    func backup() async throws {
        try await store.save(sample)
        let values = try store.folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test("caches directory setup across saves and recovers if the folder disappears")
    func cachesAndRecoversDirectorySetup() async throws {
        try await store.save(sample)
        #expect(await store.directorySetupCount == 1)

        var updated = sample
        updated.savedLifelines.append("kesem")
        try await store.save(updated)
        #expect(await store.directorySetupCount == 1)
        #expect(await store.load() == .found(updated))

        // Removing the folder externally forces directory setup to run again on the next save.
        try FileManager.default.removeItem(at: store.folder)
        try await store.save(sample)
        #expect(await store.directorySetupCount == 2)
        #expect(await store.load() == .found(sample))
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
