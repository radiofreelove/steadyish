import Foundation
import Testing

@testable import Steadyish

@Suite("What stays on the device")
struct LocalStoreTests {
    let folder: ScratchFolder
    let store: LocalStore
    let watermarkStore: WatermarkStore

    init() throws {
        folder = try ScratchFolder()
        let appFolder = folder.url.appending(path: "Steadyish")
        store = LocalStore(folder: appFolder)
        watermarkStore = WatermarkStore(folder: appFolder)
    }

    private var sample: PersonalState {
        var state = AppState()
        state.apply(.toggleSavedLifeline("dollar-for"))
        state.apply(.setLifelineProgress("dollar-for", .applied))
        state.apply(.setLifelineNote("dollar-for", "Sarah Chen - check Jan 4"))
        state.apply(.editUrgent(slot: 0, text: "Refill the pharmacy order"))
        state.apply(.setFillValue(.name, "Dana"))
        return state.personal
    }

    @Test("legacy file without lifeline_progress or lifeline_notes defaults cleanly")
    func legacyWithoutProgress() async throws {
        try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        let legacy = #"{"include_kids":false,"saved_lifelines":["dollar-for"]}"#
        try Data(legacy.utf8).write(to: store.file)
        guard case .found(let personal) = await store.load() else {
            Issue.record("expected saved state")
            return
        }
        #expect(personal.savedLifelines == ["dollar-for"])
        #expect(personal.lifelineProgress == ["dollar-for": .toCheck])
        #expect(personal.lifelineNotes.isEmpty)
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

    @Test("watermark comes back the way it was saved")
    func watermarkRoundTrip() throws {
        #expect(watermarkStore.load() == nil)
        let mark = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_800_000_000),
            payloadSHA256: String(repeating: "a", count: 64)
        )
        try watermarkStore.save(mark)
        #expect(watermarkStore.load() == mark)
    }

    @Test("watermark never moves backward or swaps digests at the same timestamp")
    func watermarkMonotonicity() throws {
        let older = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_799_000_000),
            payloadSHA256: String(repeating: "1", count: 64)
        )
        let current = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_800_000_000),
            payloadSHA256: String(repeating: "2", count: 64)
        )
        let sameTimeDifferentDigest = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_800_000_000),
            payloadSHA256: String(repeating: "3", count: 64)
        )
        let newer = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_801_000_000),
            payloadSHA256: String(repeating: "4", count: 64)
        )

        try watermarkStore.save(current)
        try watermarkStore.save(older)
        #expect(watermarkStore.load() == current)
        try watermarkStore.save(sameTimeDifferentDigest)
        #expect(watermarkStore.load() == current)
        try watermarkStore.save(newer)
        #expect(watermarkStore.load() == newer)
    }

    @Test("a damaged watermark file is ignored")
    func watermarkDamagedFile() throws {
        let mark = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_800_000_000),
            payloadSHA256: String(repeating: "a", count: 64)
        )
        try watermarkStore.save(mark)
        try Data("{ nonsense".utf8).write(to: watermarkStore.file)
        #expect(watermarkStore.load() == nil)
    }

    @Test("watermark file is left out of backups")
    func watermarkBackup() throws {
        let mark = Watermark(
            publishedAt: Date(timeIntervalSince1970: 1_800_000_000),
            payloadSHA256: String(repeating: "a", count: 64)
        )
        try watermarkStore.save(mark)
        let folderValues = try watermarkStore.folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        let fileValues = try watermarkStore.file.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(folderValues.isExcludedFromBackup == true)
        #expect(fileValues.isExcludedFromBackup == true)
    }

    @Test("comfort settings survive a restart")
    func comfort() throws {
        let name = "steadyish-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ComfortStore(defaults: defaults)
        #expect(store.load() == ComfortSettings())
        let chosen = ComfortSettings(
            palette: .evening, scaleMilli: 1200, thumbSide: .left, hapticsEnabled: false
        )
        store.save(chosen)
        #expect(ComfortStore(defaults: defaults).load() == chosen)
    }

    @Test("legacy comfort settings without haptics_enabled default vibration on")
    func legacyComfortWithoutHaptics() throws {
        let name = "steadyish-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let legacy = #"{"palette":"evening","scale_milli":1200,"thumb_side":"left"}"#
        defaults.set(Data(legacy.utf8), forKey: "comfort_settings_v1")
        let loaded = ComfortStore(defaults: defaults).load()
        #expect(loaded.palette == .evening)
        #expect(loaded.scaleMilli == 1200)
        #expect(loaded.thumbSide == .left)
        #expect(loaded.hapticsEnabled)
    }
}
