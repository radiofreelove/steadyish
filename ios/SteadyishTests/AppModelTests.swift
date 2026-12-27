import CryptoKit
import Foundation
import Observation
import os
import Testing

@testable import Steadyish

@MainActor
@Suite("The app as a whole")
struct AppModelTests {
    let folder: ScratchFolder
    let site = FakeSite()
    let motor = FakeMotor()
    let speaker = FakeSpeaker()
    let key = Curve25519.Signing.PrivateKey()
    let clock = Clock()
    let bundled: Edition
    let defaults: UserDefaults

    @MainActor
    final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        var awake = false
    }

    init() throws {
        folder = try ScratchFolder()
        bundled = try bundledEdition()
        defaults = try #require(UserDefaults(suiteName: folder.url.lastPathComponent))
    }

    /// A fresh start of the app over the same files.
    private func launch(
        bundled: Edition? = nil,
        store: LocalStore? = nil,
        saveDelay: Duration = .milliseconds(350)
    ) -> AppModel {
        let clock = clock
        let time = clock.now
        let appFolder = folder.url.appending(path: "Steadyish")
        return AppModel(
            bundled: bundled ?? self.bundled,
            fetcher: EditionFetcher(
                loader: site,
                verifier: EditionVerifier(
                    trustedKeys: [SignedFeed.keyID: key.publicKey.rawRepresentation]
                ),
                folder: folder.url,
                now: { time }
            ),
            store: store ?? LocalStore(folder: appFolder),
            watermarkStore: WatermarkStore(folder: appFolder),
            comfortStore: ComfortStore(defaults: defaults),
            motor: motor,
            speaker: speaker,
            saveDelay: saveDelay,
            now: { clock.now },
            keepAwake: { clock.awake = $0 }
        )
    }

    private func publish(hoursAgo: Double = 1, change: (inout [String: Any]) throws -> Void = { _ in }) async throws {
        let date = clock.now.addingTimeInterval(-3600 * hoursAgo)
        let feed = try SignedFeed(publishedAt: date, key: key, change: change)
        await site.serve(.success(feed.envelope))
    }

    // MARK: The guide

    @Test("opens with the guide that came with the app")
    func bundledGuide() async {
        let model = launch()
        #expect(model.edition == bundled)
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: UIText.bundledGuide))
        await model.resume()
        #expect(model.edition == bundled)
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: UIText.bundledGuide))
    }

    @Test("shows a newer guide, and keeps it for the next launch")
    func newGuide() async throws {
        try await publish { $0["weekly_drop"] = try SignedFeed.weeklyDrop() }
        let model = launch()
        await model.resume()
        #expect(!model.edition.weeklyDrop.isEmpty)
        let line = UIText.editionOf.filling(longDay(model.edition.editionDate))
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: line))

        await site.serve(.failure(URLError(.notConnectedToInternet)))
        let later = launch()
        await later.resume()
        #expect(later.edition == model.edition)
        #expect(await site.requests.count == 1)
    }

    @Test("asks again after six hours, not before", arguments: [(5.0, 1), (7.0, 2), (-30.0, 2)])
    func asksAgain(hours: Double, requests: Int) async throws {
        try await publish()
        let model = launch()
        await model.resume()
        clock.now += 3600 * hours
        await model.resume()
        #expect(await site.requests.count == requests)
    }

    @Test("says so when there is no connection, and when a guide fails its checks")
    func problems() async throws {
        try await publish()
        let model = launch()
        await model.resume()
        let good = model.edition

        clock.now += 86400
        await site.serve(.failure(URLError(.notConnectedToInternet)))
        await model.resume()
        #expect(
            model.smallPrint(of: .lifelines)
                == SmallPrint(words: AppCopy.offlineCached, isNews: true, recovery: .retryGuide)
        )
        await site.serve(.success(Data("<html>".utf8)))
        await model.resume()
        #expect(
            model.smallPrint(of: .lifelines)
                == SmallPrint(words: AppCopy.verifyFailed, isNews: true, recovery: .retryGuide)
        )
        #expect(model.edition == good)

        try await publish()
        await model.resume()
        let line = UIText.editionOf.filling(longDay(model.edition.editionDate))
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: line))
    }

    @Test("manual refresh retries before six hours, prevents overlap, and clears problems")
    func manualRefresh() async throws {
        try await publish()
        let model = launch()
        await model.resume()
        #expect(await site.requests.count == 1)

        // Within the six-hour window, resume() skips the network, but refresh() retries.
        clock.now += 3600
        await site.serve(.failure(URLError(.notConnectedToInternet)))
        await model.resume()
        #expect(await site.requests.count == 1)

        await model.refresh()
        #expect(await site.requests.count == 2)
        #expect(model.problem == .offline)
        #expect(
            model.smallPrint(of: .lifelines)
                == SmallPrint(words: AppCopy.offlineCached, isNews: true, recovery: .retryGuide)
        )

        // Overlapping manual refresh calls are ignored while a fetch is in flight.
        try await publish()
        await site.hold()
        let inFlight = Task { await model.refresh() }
        for _ in 0..<20 where !model.isRefreshing { await Task.yield() }
        #expect(model.isRefreshing)
        await model.refresh()
        await site.release()
        await inFlight.value

        #expect(!model.isRefreshing)
        #expect(await site.requests.count == 3)
        #expect(model.problem == nil)
        let line = UIText.editionOf.filling(longDay(model.edition.editionDate))
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: line))
    }

    @Test("a program that closed for good leaves the saved list, and that is mentioned once")
    func retiredProgram() async throws {
        let model = launch()
        await model.resume()
        model.send(.toggleSavedLifeline("dollar-for"))
        try await publish { edition in
            let programs = edition["lifelines"] as? [[String: Any]] ?? []
            edition["lifelines"] = programs.filter { $0["id"] as? String != "dollar-for" }
            edition["retired_ids"] = ["dollar-for"]
        }
        await model.resume()
        #expect(model.state.personal.savedLifelines.isEmpty)
        #expect(model.state.retiredNotice == 1)
        await launch().resume()
        #expect(launch().state.retiredNotice == 0)
    }

    // MARK: What the reader saves

    @Test("brings back what was saved and typed")
    func remembers() async {
        let model = launch()
        await model.resume()
        model.send(.toggleSavedLifeline("dollar-for"))
        model.send(.setLifelineProgress("dollar-for", .applied))
        model.send(.selectSavedStatusFilter(.applied))
        model.send(.editUrgent(slot: 0, text: "Call the school"))
        model.send(.setPalette(.evening))
        await model.flushPersonal()
        #expect(model.isKeeping)
        #expect(model.smallPrint(of: .shield) == SmallPrint(words: UIText.staysHere))
        #expect(model.savedStatusFilter == .applied)

        let later = launch()
        #expect(later.state.comfort.palette == .evening)
        await later.resume()
        #expect(later.state.personal == model.state.personal)
        #expect(later.savedStatusFilter == nil)
    }

    @Test("haptics preference syncs with PocketStoneEngine and persists across launch")
    func hapticsPreferenceSyncsAndPersists() {
        let model = launch()
        #expect(model.comfort.hapticsEnabled)
        #expect(model.stone.hapticsEnabled)
        #expect(model.stone.canBeFelt)

        model.send(.setHapticsEnabled(false))
        #expect(!model.comfort.hapticsEnabled)
        #expect(!model.stone.hapticsEnabled)
        #expect(!model.stone.canBeFelt)

        model.stone.startWithoutHolding()
        #expect(model.stone.stage == .running)
        #expect(motor.played.isEmpty)

        let later = launch()
        #expect(!later.comfort.hapticsEnabled)
        #expect(!later.stone.hapticsEnabled)
        #expect(!later.stone.canBeFelt)
    }

    @Test("clearing blanks empties all three fields and saves the cleared state")
    func clearsBlanks() async {
        let model = launch()
        await model.resume()
        model.send(.setFillValue(.name, "Sam"))
        model.send(.setFillValue(.partner, "Alex"))
        model.send(.setFillValue(.day, "Thursday"))
        await model.flushPersonal()
        #expect(model.state.personal.fillValues.count == 3)

        model.send(.clearFillValues)
        #expect(model.state.personal.fillValues.isEmpty)
        await model.flushPersonal()

        let later = launch()
        await later.resume()
        #expect(later.state.personal.fillValues.isEmpty)
    }

    @Test("never writes over a file it could not read")
    func leavesLockedFileAlone() async throws {
        let store = LocalStore(folder: folder.url.appending(path: "Steadyish"))
        try FileManager.default.createDirectory(at: store.file, withIntermediateDirectories: true)
        let model = launch(store: store)
        await model.resume()
        #expect(await store.load() == .locked)

        model.send(.editUrgent(slot: 0, text: "Should not overwrite"))
        await model.flushPersonal()
        #expect(await store.saveCount == 0)

        try FileManager.default.removeItem(at: store.file)
        var personal = PersonalState()
        personal.savedLifelines = ["kesem"]
        try await store.save(personal)
        await model.resume()
        #expect(model.state.personal.savedLifelines == ["kesem"])
    }

    @Test("admits it when nothing can be saved, across every tab, and recovers after clearing clips")
    func fullDevice() async throws {
        let model = launch()
        await model.resume()
        // A file where the folder should be makes every save fail.
        let path = folder.url.appending(path: "Steadyish")
        try? FileManager.default.removeItem(at: path)
        try Data().write(to: path)
        model.send(.editDelegate("Dog walk"))
        await model.flushPersonal()
        #expect(!model.isKeeping)
        let notice = SmallPrint(words: UIText.notKept, isNews: true, recovery: .openComfort)
        for tab in AppTab.allCases {
            #expect(model.smallPrint(of: tab) == notice)
        }
        #expect(model.state.personal.triage.delegate.text == "Dog walk")

        // Freeing space and clearing downloaded audio retries saving and clears the warning.
        try FileManager.default.removeItem(at: path)
        await model.clearClips()
        #expect(model.isKeeping)
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: UIText.bundledGuide))
        #expect(model.smallPrint(of: .resets) == SmallPrint(words: UIText.noScore))
        #expect(model.smallPrint(of: .shield) == SmallPrint(words: UIText.staysHere))

        let later = launch()
        await later.resume()
        #expect(later.state.personal.triage.delegate.text == "Dog walk")
    }

    @Test("coalesces rapid edits into a single background write after typing pauses")
    func coalescesRapidEdits() async throws {
        let store = LocalStore(folder: folder.url.appending(path: "Steadyish"))
        let model = launch(store: store, saveDelay: .milliseconds(80))
        await model.resume()

        let typed = "Call the pharmacy"
        for length in 1...typed.count {
            model.send(.editUrgent(slot: 0, text: String(typed.prefix(length))))
        }
        model.send(.setFillValue(.name, "Dana"))

        // State updates stay immediate in memory, with zero synchronous disk writes.
        #expect(model.state.personal.triage.first.text == typed)
        #expect(model.state.personal.fillValues[.name] == "Dana")
        #expect(!FileManager.default.fileExists(atPath: store.file.path(percentEncoded: false)))
        #expect(await store.saveCount == 0)

        for _ in 0..<40 {
            if await store.saveCount > 0 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(await store.saveCount == 1)
        #expect(await store.load() == .found(model.state.personal))
    }

    @Test("flushPersonal persists pending edits immediately without waiting for debounce")
    func flushPersonalWritesImmediately() async {
        let store = LocalStore(folder: folder.url.appending(path: "Steadyish"))
        let model = launch(store: store, saveDelay: .seconds(10))
        await model.resume()

        model.send(.editUrgent(slot: 0, text: "Pick up prescriptions"))
        #expect(!FileManager.default.fileExists(atPath: store.file.path(percentEncoded: false)))

        await model.flushPersonal()
        #expect(await store.saveCount == 1)
        #expect(await store.load() == .found(model.state.personal))

        // Flushing again when nothing is dirty does not write redundantly.
        await model.flushPersonal()
        #expect(await store.saveCount == 1)
    }

    @Test("overlapping resume calls load personal state only once")
    func overlappingResumeLoadsOnce() async throws {
        let store = LocalStore(folder: folder.url.appending(path: "Steadyish"))
        var saved = PersonalState()
        saved.savedLifelines = ["dollar-for"]
        try await store.save(saved)

        let model = launch(store: store)
        async let first: Void = model.resume()
        async let second: Void = model.resume()
        _ = await (first, second)

        #expect(await store.loadCount == 1)
        #expect(model.state.personal == saved)
    }

    @Test("benchmark: 50 rapid keystrokes drop from 50 direct writes to 0 synchronous main-thread writes and 1 coalesced write")
    func benchmarkFiftyKeystrokes() async throws {
        // Baseline: writing once per keystroke performs 50 disk writes.
        let baselineStore = LocalStore(folder: folder.url.appending(path: "Baseline"))
        var baselineState = AppState()
        for step in 1...50 {
            baselineState.apply(.editUrgent(slot: 0, text: String(repeating: "a", count: step)))
            try await baselineStore.save(baselineState.personal)
        }
        #expect(await baselineStore.saveCount == 50)

        // After: 50 rapid keystrokes on @MainActor trigger 0 synchronous writes and 1 coalesced background write.
        let store = LocalStore(folder: folder.url.appending(path: "Steadyish"))
        let model = launch(store: store, saveDelay: .milliseconds(80))
        await model.resume()

        for step in 1...50 {
            model.send(.editUrgent(slot: 0, text: String(repeating: "a", count: step)))
        }
        #expect(!FileManager.default.fileExists(atPath: store.file.path(percentEncoded: false)))
        #expect(await store.saveCount == 0)

        for _ in 0..<40 {
            if await store.saveCount > 0 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(await store.saveCount == 1)
        #expect(await store.load() == .found(model.state.personal))
    }

    // MARK: One thing at a time

    private func voiced(_ model: AppModel) -> ResetItem { model.edition.resets[0] }

    private func withClip(_ reset: ResetItem, data: Data) -> ResetItem {
        let sha256 = Digest.hex(data)
        let audio = AudioAsset(
            url: AudioAsset.address(clipID: reset.id, sha256: sha256),
            sha256: sha256,
            durationSeconds: 90,
            bytes: data.count,
            voiceId: "steadyish-dry-warm-v1",
            codec: "aac-lc-64k-mono-48k"
        )
        return ResetItem(
            id: reset.id, situation: reset.situation, title: reset.title,
            subtitle: reset.subtitle, durationSeconds: reset.durationSeconds,
            evidenceMechanism: reset.evidenceMechanism, skepticNote: reset.skepticNote,
            citationUrl: reset.citationUrl, hapticPattern: reset.hapticPattern,
            audio: audio, transcript: reset.transcript
        )
    }

    @Test("the pacer and the voice take turns")
    func takeTurns() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        model.stone.startWithoutHolding()
        model.player.readAloud(reset)
        #expect(model.stone.stage == .paused)
        #expect(!model.stone.shouldAnnouncePause)
        model.stone.press()
        #expect(model.player.stage(for: reset) == .paused)
    }

    @Test("suppresses pacer pause announcements on audio handoff, sheets, and leaving screen")
    func silentPauseSuppression() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.send(.selectTab(.resets))
        model.open(reset)

        model.stone.startWithoutHolding()
        model.handleMagicTap()
        #expect(model.stone.stage == .paused)
        #expect(model.stone.shouldAnnouncePause)

        model.stone.startWithoutHolding()
        model.player.readAloud(reset)
        #expect(model.stone.stage == .paused)
        #expect(!model.stone.shouldAnnouncePause)
        model.player.stop()

        model.stone.startWithoutHolding()
        model.sheet = .comfort
        #expect(model.stone.stage == .paused)
        #expect(!model.stone.shouldAnnouncePause)
        model.sheet = nil

        model.stone.startWithoutHolding()
        model.leaveScreen()
        #expect(model.stone.stage == .paused)
        #expect(!model.stone.shouldAnnouncePause)
    }

    @Test("Magic Tap pauses active playback or pacer first, then routes by stage and last active control")
    func magicTapPriority() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.send(.selectTab(.resets))
        model.open(reset)

        // Ready on open reset with no sheet starts the pacer hands-free.
        model.handleMagicTap()
        #expect(model.stone.stage == .running)
        #expect(!model.stone.isHeld)

        // Running pacer pauses on Magic Tap, even if focus moved or tab changed.
        model.send(.selectTab(.lifelines))
        model.handleMagicTap()
        #expect(model.stone.stage == .paused)
        #expect(model.stone.shouldAnnouncePause)

        // Off the Resets tab with audio idle, Magic Tap does not restart the pacer.
        model.handleMagicTap()
        #expect(model.stone.stage == .paused)

        // Back on the Resets tab with no sheet, Magic Tap resumes the paused pacer.
        model.send(.selectTab(.resets))
        model.handleMagicTap()
        #expect(model.stone.stage == .running)

        // Starting audio pauses the pacer silently; Magic Tap then toggles audio.
        model.player.readAloud(reset)
        #expect(model.player.isPlaying)
        #expect(model.stone.stage == .paused)
        #expect(!model.stone.shouldAnnouncePause)

        model.handleMagicTap()
        #expect(model.player.isPaused)
        #expect(model.stone.stage == .paused)

        // Audio was last active, so Magic Tap on the reset stage resumes audio rather than the pacer.
        model.handleMagicTap()
        #expect(model.player.isPlaying)
        #expect(model.stone.stage == .paused)

        // Switching to the pacer pauses audio; after pausing the pacer, Magic Tap resumes the pacer.
        model.stone.startWithoutHolding()
        #expect(model.stone.stage == .running)
        #expect(model.player.isPaused)

        model.handleMagicTap()
        #expect(model.stone.stage == .paused)
        #expect(model.player.isPaused)

        model.handleMagicTap()
        #expect(model.stone.stage == .running)
        #expect(model.player.isPaused)

        // With a sheet open or on another tab, Magic Tap resumes paused audio instead of starting the pacer.
        model.sheet = .comfort
        #expect(model.stone.stage == .paused)
        #expect(model.player.isPaused)

        model.handleMagicTap()
        #expect(model.player.isPlaying)
        #expect(model.stone.stage == .paused)

        // Playing audio pauses on Magic Tap even from another tab.
        model.sheet = nil
        model.send(.selectTab(.shield))
        model.handleMagicTap()
        #expect(model.player.isPaused)

        // Paused audio resumes on Magic Tap from another tab.
        model.handleMagicTap()
        #expect(model.player.isPlaying)

        // Closing the reset stops both and makes Magic Tap a no-op.
        model.closeReset()
        model.send(.selectTab(.resets))
        model.handleMagicTap()
        #expect(!model.player.isPlaying && !model.player.isPaused)
        #expect(model.stone.stage == .ready)
    }

    @Test("leaving a reset ends both")
    func leavesReset() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        #expect(model.openReset == reset)
        #expect(model.stone.pattern == reset.hapticPattern)
        model.player.readAloud(reset)
        model.closeReset()
        #expect(model.openReset == nil)
        #expect(model.player.stage(for: reset) == .idle)
        #expect(model.stone.stage == .ready)
    }

    @Test("locking the screen pauses the pacer but not the voice")
    func background() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        model.stone.startWithoutHolding()
        model.leaveScreen()
        #expect(model.stone.stage == .paused)
        model.player.readAloud(reset)
        model.leaveScreen()
        #expect(model.player.stage(for: reset) == .playing)
    }

    @Test("leaving an active scene releases the screen-awake lock")
    func inactiveReleasesKeepAwake() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        model.stone.startWithoutHolding()
        #expect(clock.awake)
        #expect(motor.isRunning)
        model.leaveScreen()
        #expect(model.stone.stage == .paused)
        #expect(!clock.awake)
        #expect(!motor.isRunning)
    }

    @Test("opening any sheet pauses hands-free haptics and stays paused on dismiss", arguments: AppSheet.allCases)
    func sheetPausesHaptics(sheet: AppSheet) async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        model.stone.startWithoutHolding()
        #expect(model.stone.stage == .running)
        #expect(motor.isRunning && clock.awake)
        model.sheet = sheet
        #expect(model.stone.stage == .paused)
        #expect(!motor.isRunning && !clock.awake)
        model.sheet = nil
        #expect(model.stone.stage == .paused)
        #expect(!motor.isRunning && !clock.awake)
    }

    @Test("opening any sheet pauses spoken audio and stays paused on dismiss", arguments: AppSheet.allCases)
    func sheetPausesAudio(sheet: AppSheet) async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        model.player.readAloud(reset)
        #expect(model.player.stage(for: reset) == .playing)
        #expect(speaker.opened.first?.isPlaying == true)
        model.sheet = sheet
        #expect(model.player.stage(for: reset) == .paused)
        #expect(speaker.opened.first?.isPlaying == false)
        model.sheet = nil
        #expect(model.player.stage(for: reset) == .paused)
        #expect(speaker.opened.first?.isPlaying == false)
    }

    @Test("opening a sheet stops an in-flight audio download so playback never starts behind it", arguments: [
        AppSheet.crisis, .comfort, .glossary, .about, .saved,
    ])
    func sheetStopsFetchingAudio(sheet: AppSheet) async throws {
        let model = launch()
        await model.resume()
        let clip = Data("a recording, as far as anybody here can tell".utf8)
        let reset = withClip(voiced(model), data: clip)
        let url = try #require(reset.audio?.url)
        model.open(reset)
        await site.serve(.success(clip), at: url)
        await site.hold()
        let before = await site.requests.count
        async let playing: Void = model.player.play(reset)
        while await site.requests.count == before { await Task.yield() }
        #expect(model.player.stage(for: reset) == .fetching)
        model.sheet = sheet
        #expect(model.player.stage(for: reset) == .idle)
        await site.release()
        await playing
        #expect(model.player.stage(for: reset) == .idle)
        #expect(speaker.opened.isEmpty)
        model.sheet = nil
        #expect(model.player.stage(for: reset) == .idle)
    }

    @Test("an open reset follows the new guide, and closes if the guide dropped it")
    func openResetFollowsGuide() async throws {
        let model = launch()
        await model.resume()
        model.open(model.edition.resets[0])
        try await publish { edition in
            edition["resets"] = Array((edition["resets"] as? [[String: Any]] ?? []).dropFirst())
        }
        await model.resume()
        #expect(model.openReset == nil)
    }

    @Test("dates keep their day wherever the reader is")
    func dates() {
        #expect(longDay("2027-01-19", locale: Locale(identifier: "en_US")) == "January 19, 2027")
        #expect(longDay("2027-01-19T03:00:00Z", locale: Locale(identifier: "en_US")) == "January 19, 2027")
        #expect(longDay("soon") == "soon")
    }

    // MARK: Observable slices

    private func notifiedSlices(of model: AppModel, during change: () -> Void) -> Set<String> {
        let hit = OSAllocatedUnfairLock(initialState: Set<String>())
        func watch(_ name: String, _ read: () -> Void) {
            withObservationTracking {
                read()
            } onChange: {
                hit.withLock { _ = $0.insert(name) }
            }
        }
        watch("state") { _ = model.state }
        watch("tab") { _ = model.tab }
        watch("comfort") { _ = model.comfort }
        watch("retiredNotice") { _ = model.retiredNotice }
        watch("category") { _ = model.category }
        watch("resetOrder") { _ = model.resetOrder }
        watch("searchQuery") { _ = model.searchQuery }
        watch("openOnly") { _ = model.openOnly }
        watch("maxApplyTime") { _ = model.maxApplyTime }
        watch("savedStatusFilter") { _ = model.savedStatusFilter }
        watch("includeKids") { _ = model.includeKids }
        watch("savedLifelines") { _ = model.savedLifelines }
        watch("savedLifelineIDs") { _ = model.savedLifelineIDs }
        watch("lifelineProgress") { _ = model.lifelineProgress }
        watch("readDrops") { _ = model.readDrops }
        watch("isCaughtUp") { _ = model.isCaughtUp }
        watch("favoriteResets") { _ = model.favoriteResets }
        watch("favoriteResetIDs") { _ = model.favoriteResetIDs }
        watch("triage") { _ = model.triage }
        watch("clearedTriage") { _ = model.clearedTriage }
        watch("removedLifeline") { _ = model.removedLifeline }
        watch("fillValues") { _ = model.fillValues }
        watch("categories") { _ = model.categories }
        watch("categoryCounts") { _ = model.categoryCounts }
        watch("openLifelineCount") { _ = model.openLifelineCount }
        watch("scopedLifelineCount") { _ = model.scopedLifelineCount }
        watch("activeFilterCount") { _ = model.activeFilterCount }
        watch("visibleLifelines") { _ = model.visibleLifelines }
        watch("savedLifelineItems") { _ = model.savedLifelineItems }
        watch("filteredSavedLifelineItems") { _ = model.filteredSavedLifelineItems }
        watch("savedStatusCounts") { _ = model.savedStatusCounts }
        watch("orderedResets") { _ = model.orderedResets }
        change()
        return hit.withLock { $0 }
    }

    private func assertSlicesMatchState(_ model: AppModel) {
        #expect(model.tab == model.state.tab)
        #expect(model.comfort == model.state.comfort)
        #expect(model.stone.hapticsEnabled == model.state.comfort.hapticsEnabled)
        #expect(model.retiredNotice == model.state.retiredNotice)
        #expect(model.category == model.state.category)
        #expect(model.resetOrder == model.state.resetOrder)
        #expect(model.searchQuery == model.state.searchQuery)
        #expect(model.openOnly == model.state.openOnly)
        #expect(model.maxApplyTime == model.state.maxApplyTime)
        #expect(model.savedStatusFilter == model.state.savedStatusFilter)
        #expect(model.includeKids == model.state.personal.includeKids)
        #expect(model.savedLifelines == model.state.personal.savedLifelines)
        #expect(model.savedLifelineIDs == Set(model.state.personal.savedLifelines))
        #expect(model.lifelineProgress == model.state.personal.lifelineProgress)
        #expect(model.readDrops == model.state.personal.readDrops)
        #expect(model.isCaughtUp == model.state.isCaughtUp(with: model.edition))
        #expect(model.favoriteResets == model.state.personal.favoriteResets)
        #expect(model.favoriteResetIDs == Set(model.state.personal.favoriteResets))
        #expect(model.triage == model.state.personal.triage)
        #expect(model.clearedTriage == model.state.clearedTriage)
        #expect(model.removedLifeline == model.state.removedLifeline)
        #expect(model.fillValues == model.state.personal.fillValues)
        #expect(model.categories == model.state.categories)
        #expect(model.lifelineCount(for: nil) == model.state.lifelineCount(for: nil, in: model.edition))
        for cat in LifelineCategory.allCases {
            #expect(model.lifelineCount(for: cat) == model.state.lifelineCount(for: cat, in: model.edition))
        }
        #expect(model.openLifelineCount == model.state.openLifelineCount(in: model.edition))
        #expect(model.scopedLifelineCount == model.state.scopedLifelineCount(in: model.edition))
        #expect(model.activeFilterCount == model.state.activeFilterCount)
        #expect(model.visibleLifelines == model.state.lifelines(in: model.edition))
        #expect(model.savedLifelineItems == model.state.savedLifelines(in: model.edition))
        #expect(model.filteredSavedLifelineItems == model.state.filteredSavedLifelines(in: model.edition))
        #expect(model.savedLifelineCount(for: nil) == model.state.savedLifelineCount(for: nil, in: model.edition))
        for progress in LifelineProgress.allCases {
            #expect(
                model.savedLifelineCount(for: progress)
                    == model.state.savedLifelineCount(for: progress, in: model.edition)
            )
        }
        #expect(model.orderedResets == model.state.resets(in: model.edition))
    }

    @Test("editing triage, fill values, saved lifelines, and favorite resets notifies only owning slices")
    func sliceObservationIsolation() async {
        let model = launch()
        await model.resume()

        let urgentHit = notifiedSlices(of: model) {
            model.send(.editUrgent(slot: 0, text: "Call the school"))
        }
        #expect(urgentHit == ["triage"])

        let delegateHit = notifiedSlices(of: model) {
            model.send(.editDelegate("Pick up groceries"))
        }
        #expect(delegateHit == ["triage"])

        let leaveHit = notifiedSlices(of: model) {
            model.send(.editLeaveUndone("Fold laundry"))
        }
        #expect(leaveHit == ["triage"])

        let noOpHit = notifiedSlices(of: model) {
            model.send(.editLeaveUndone("Fold laundry"))
        }
        #expect(noOpHit.isEmpty)

        let fillHit = notifiedSlices(of: model) {
            model.send(.setFillValue(.name, "Sam"))
        }
        #expect(fillHit == ["fillValues"])

        let saveHit = notifiedSlices(of: model) {
            model.send(.toggleSavedLifeline("dollar-for"))
        }
        #expect(
            saveHit == [
                "savedLifelines", "savedLifelineIDs", "lifelineProgress",
                "savedLifelineItems", "filteredSavedLifelineItems", "savedStatusCounts",
            ]
        )

        let unsaveHit = notifiedSlices(of: model) {
            model.send(.toggleSavedLifeline("dollar-for"))
        }
        #expect(
            unsaveHit == [
                "savedLifelines", "savedLifelineIDs", "lifelineProgress",
                "savedLifelineItems", "filteredSavedLifelineItems", "savedStatusCounts",
                "removedLifeline",
            ]
        )

        let undoHit = notifiedSlices(of: model) {
            model.send(.undoUnsaveLifeline)
        }
        #expect(
            undoHit == [
                "savedLifelines", "savedLifelineIDs", "lifelineProgress",
                "savedLifelineItems", "filteredSavedLifelineItems", "savedStatusCounts",
                "removedLifeline",
            ]
        )

        let savedFilterHit = notifiedSlices(of: model) {
            model.send(.selectSavedStatusFilter(.applied))
        }
        #expect(savedFilterHit == ["savedStatusFilter", "filteredSavedLifelineItems"])
        model.send(.selectSavedStatusFilter(nil))

        model.send(.toggleSavedLifeline("dollar-for"))
        let dismissHit = notifiedSlices(of: model) {
            model.send(.dismissRemovedLifeline)
        }
        #expect(dismissHit == ["removedLifeline"])

        let unsaveHit = notifiedSlices(of: model) {
            model.send(.toggleSavedLifeline("dollar-for"))
        }
        #expect(
            unsaveHit == [
                "savedLifelines", "savedLifelineIDs", "lifelineProgress", "savedLifelineItems", "removedLifeline",
            ]
        )

        let undoHit = notifiedSlices(of: model) {
            model.send(.undoUnsaveLifeline)
        }
        #expect(
            undoHit == [
                "savedLifelines", "savedLifelineIDs", "lifelineProgress", "savedLifelineItems", "removedLifeline",
            ]
        )

        model.send(.toggleSavedLifeline("dollar-for"))
        let dismissHit = notifiedSlices(of: model) {
            model.send(.dismissRemovedLifeline)
        }
        #expect(dismissHit == ["removedLifeline"])

        let resetID = model.edition.resets[1].id
        let pinHit = notifiedSlices(of: model) {
            model.send(.toggleFavoriteReset(resetID))
        }
        #expect(pinHit == ["favoriteResets", "favoriteResetIDs", "orderedResets"])

        let orderHit = notifiedSlices(of: model) {
            model.send(.selectResetOrder(.shortestFirst))
        }
        #expect(orderHit == ["resetOrder", "orderedResets"])
    }

    @Test("slices stay equal to AppState across init, events, file restore, and new editions")
    func slicesStayInSync() async throws {
        let model = launch()
        assertSlicesMatchState(model)

        await model.resume()
        assertSlicesMatchState(model)

        let events: [AppEvent] = [
            .selectTab(.shield),
            .setIncludeKids(true),
            .selectCategory(.kidsAtHome),
            .selectResetOrder(.shortestFirst),
            .selectResetOrder(.twoMinutesOrLess),
            .selectResetOrder(.all),
            .setSearchQuery("rent"),
            .setOpenOnly(true),
            .setMaxApplyTime(.tenMinutes),
            .clearFieldGuideFilters,
            .setIncludeKids(false),
            .toggleSavedLifeline("dollar-for"),
            .setLifelineProgress("dollar-for", .applied),
            .selectSavedStatusFilter(.applied),
            .selectSavedStatusFilter(nil),
            .toggleSavedLifeline("dollar-for"),
            .undoUnsaveLifeline,
            .toggleSavedLifeline("dollar-for"),
            .dismissRemovedLifeline,
            .toggleSavedLifeline("dollar-for"),
            .setLifelineProgress("dollar-for", .applied),
            .toggleFavoriteReset(model.edition.resets[1].id),
            .editUrgent(slot: 0, text: "Call clinic"),
            .toggleUrgent(slot: 0),
            .editUrgent(slot: 1, text: "Email work"),
            .editDelegate("Pick up meds"),
            .toggleDelegate,
            .editLeaveUndone("Dishes"),
            .resetForTomorrow,
            .undoReset,
            .setFillValue(.name, "Jordan"),
            .setPalette(.evening),
            .setScale(WireLimits.comfortScales.last ?? 1000),
            .setThumbSide(.left),
            .setHapticsEnabled(false),
        ]
        for event in events {
            model.send(event)
            assertSlicesMatchState(model)
        }
        await model.flushPersonal()

        // Restoring saved comfort and personal state on a fresh launch keeps every slice in sync.
        let restored = launch()
        assertSlicesMatchState(restored)
        await restored.resume()
        assertSlicesMatchState(restored)

        // Adopting a new edition with a weekly drop and a retired saved program updates every slice.
        try await publish { edition in
            edition["weekly_drop"] = try SignedFeed.weeklyDrop()
            let programs = edition["lifelines"] as? [[String: Any]] ?? []
            edition["lifelines"] = programs.filter { $0["id"] as? String != "dollar-for" }
            edition["retired_ids"] = ["dollar-for"]
        }
        clock.now += 86400
        await restored.resume()
        assertSlicesMatchState(restored)
        #expect(restored.retiredNotice == 1)
        #expect(!restored.isCaughtUp)

        for drop in restored.edition.weeklyDrop {
            restored.send(.toggleDropRead(drop.id))
            assertSlicesMatchState(restored)
        }
        #expect(restored.isCaughtUp)

        restored.send(.dismissRetiredNotice)
        assertSlicesMatchState(restored)
        #expect(restored.retiredNotice == 0)
    }

    // MARK: Field guide search and filters

    @Test("filters lifelines by keyword across all five fields, status, apply time, and kids")
    func fieldGuideFiltersAndCounts() {
        var state = AppState()
        let allWithoutKids = state.lifelines(in: bundled)
        #expect(state.lifelineCount(for: nil, in: bundled) == allWithoutKids.count)

        state.apply(.setSearchQuery("  RENT  "))
        let rentMatches = state.lifelines(in: bundled)
        #expect(!rentMatches.isEmpty)
        for program in rentMatches {
            let haystack = [
                program.name,
                program.tagline,
                program.whatItActuallyIs,
                program.whoReallyQualifies,
                program.theCatch,
            ].joined(separator: " ").lowercased()
            #expect(haystack.contains("rent"))
        }

        state.apply(.setOpenOnly(true))
        #expect(state.lifelines(in: bundled).allSatisfy { $0.liveStatus == .open })

        state.apply(.setMaxApplyTime(.tenMinutes))
        #expect(state.lifelines(in: bundled).allSatisfy { $0.applyMinutes <= 10 })

        let sum = state.categories.reduce(0) { $0 + state.lifelineCount(for: $1, in: bundled) }
        #expect(sum == state.lifelineCount(for: nil, in: bundled))

        state.apply(.setIncludeKids(true))
        state.apply(.selectCategory(.moneyAndBills))
        #expect(
            state.lifelineCount(for: .moneyAndBills, in: bundled)
                == state.lifelines(in: bundled).count
        )

        state.apply(.clearFieldGuideFilters)
        #expect(state.searchQuery.isEmpty)
        #expect(!state.openOnly)
        #expect(state.maxApplyTime == .any)
        #expect(state.category == nil)
        #expect(state.personal.includeKids)
        #expect(state.activeFilterCount == 0)
    }

    @Test("openOnly resets when a new edition has zero confirmed open programs")
    func openOnlyResetsOnZeroOpenEdition() async throws {
        try await publish { edition in
            var programs = edition["lifelines"] as? [[String: Any]] ?? []
            if let index = programs.firstIndex(where: { ($0["kids_only"] as? Bool) == false }) {
                programs[index]["live_status"] = "open"
            }
            edition["lifelines"] = programs
        }
        let model = launch()
        await model.resume()
        #expect(model.openLifelineCount == 1)

        model.send(.setOpenOnly(true))
        #expect(model.openOnly)
        #expect(model.activeFilterCount == 1)
        #expect(model.visibleLifelines.count == 1)

        // Adopting a newer edition with zero open programs resets openOnly instead of stranding the user.
        try await publish(hoursAgo: 0)
        clock.now += 86400
        await model.resume()
        #expect(model.openLifelineCount == 0)
        #expect(!model.openOnly)
        #expect(model.activeFilterCount == 0)
        #expect(!model.visibleLifelines.isEmpty)
    }

    @Test("field guide search and filters stay transient and are never saved to disk")
    func fieldGuideFiltersDoNotPersist() async {
        let model = launch()
        await model.resume()
        model.send(.setSearchQuery("rent"))
        model.send(.setOpenOnly(true))
        model.send(.setMaxApplyTime(.tenMinutes))
        await model.flushPersonal()

        let later = launch()
        await later.resume()
        #expect(later.state.searchQuery.isEmpty)
        #expect(!later.state.openOnly)
        #expect(later.state.maxApplyTime == .any)
    }

    private func edition(lifelines: [Lifeline]) -> Edition {
        Edition(
            format: bundled.format,
            version: bundled.version,
            editionDate: bundled.editionDate,
            publishedAt: bundled.publishedAt,
            weeklyDrop: bundled.weeklyDrop,
            lifelines: lifelines,
            resets: bundled.resets,
            shieldScripts: bundled.shieldScripts,
            stillUsPrompts: bundled.stillUsPrompts,
            crisisHelplines: bundled.crisisHelplines,
            retiredIds: bundled.retiredIds
        )
    }

    private func assertSinglePassParity(
        _ state: AppState,
        in guide: Edition,
        searchIndex: [LifelineSearchFields]?
    ) {
        let results = state.fieldGuideResults(in: guide, searchIndex: searchIndex)
        #expect(results.visibleLifelines == state.lifelines(in: guide))
        #expect(results.categoryCounts.count == LifelineCategory.allCases.count + 1)
        #expect(results.categoryCounts[nil] == state.lifelineCount(for: nil, in: guide))
        for cat in LifelineCategory.allCases {
            #expect(results.categoryCounts[cat] == state.lifelineCount(for: cat, in: guide))
        }
    }

    @Test("single-pass fieldGuideResults matches lifelineCount and lifelines across filters and edge cases")
    func singlePassFieldGuideParity() throws {
        let index = bundled.lifelines.map(LifelineSearchFields.init)
        let first = try #require(bundled.lifelines.first)

        // Query spanning the boundary between name and tagline must not match across fields.
        let boundaryQuery = "\(first.name.suffix(4)) \(first.tagline.prefix(4))"

        let queries = [
            "",
            "   \t\n  ",
            "  ReNt  ",
            first.name,
            String(first.tagline.prefix(12)),
            String(first.whatItActuallyIs.prefix(16)),
            String(first.whoReallyQualifies.prefix(16)),
            String(first.theCatch.prefix(16)),
            boundaryQuery,
        ]

        for includeKids in [false, true] {
            for openOnly in [false, true] {
                for applyTime in ApplyTimeFilter.allCases {
                    let categories: [LifelineCategory?] = includeKids
                        ? [nil, .moneyAndBills, .kidsAtHome]
                        : [nil, .moneyAndBills]
                    for selectedCategory in categories {
                        for query in queries {
                            var state = AppState()
                            state.apply(.setIncludeKids(includeKids))
                            state.apply(.setOpenOnly(openOnly))
                            state.apply(.setMaxApplyTime(applyTime))
                            state.apply(.selectCategory(selectedCategory))
                            state.apply(.setSearchQuery(query))

                            assertSinglePassParity(state, in: bundled, searchIndex: index)
                        }
                    }
                }
            }
        }

        // Nil and mismatched searchIndex lengths fall back safely without crashing.
        var fallbackState = AppState()
        fallbackState.apply(.setSearchQuery("  RENT  "))
        assertSinglePassParity(fallbackState, in: bundled, searchIndex: nil)
        assertSinglePassParity(fallbackState, in: bundled, searchIndex: [])
        assertSinglePassParity(fallbackState, in: bundled, searchIndex: Array(index.dropLast()))

        // Non-paused lifelines stay before paused lifelines in edition order.
        let template = first
        let orderedLifelines: [Lifeline] = [
            Lifeline(
                id: "paused-first",
                name: "Alpha Paused",
                category: .moneyAndBills,
                kidsOnly: false,
                tagline: "shared-token",
                whatItActuallyIs: template.whatItActuallyIs,
                whoReallyQualifies: template.whoReallyQualifies,
                theCatch: template.theCatch,
                applyMinutes: 10,
                url: template.url,
                liveStatus: .paused,
                statusNote: template.statusNote,
                lastCheckedAt: template.lastCheckedAt
            ),
            Lifeline(
                id: "open-second",
                name: "Beta Open",
                category: .moneyAndBills,
                kidsOnly: false,
                tagline: "shared-token",
                whatItActuallyIs: template.whatItActuallyIs,
                whoReallyQualifies: template.whoReallyQualifies,
                theCatch: template.theCatch,
                applyMinutes: 10,
                url: template.url,
                liveStatus: .open,
                statusNote: template.statusNote,
                lastCheckedAt: template.lastCheckedAt
            ),
            Lifeline(
                id: "paused-third",
                name: "Gamma Paused",
                category: .moneyAndBills,
                kidsOnly: false,
                tagline: "shared-token",
                whatItActuallyIs: template.whatItActuallyIs,
                whoReallyQualifies: template.whoReallyQualifies,
                theCatch: template.theCatch,
                applyMinutes: 10,
                url: template.url,
                liveStatus: .paused,
                statusNote: template.statusNote,
                lastCheckedAt: template.lastCheckedAt
            ),
            Lifeline(
                id: "waitlist-fourth",
                name: "Delta Waitlist",
                category: .moneyAndBills,
                kidsOnly: false,
                tagline: "shared-token",
                whatItActuallyIs: template.whatItActuallyIs,
                whoReallyQualifies: template.whoReallyQualifies,
                theCatch: template.theCatch,
                applyMinutes: 10,
                url: template.url,
                liveStatus: .waitlistOrSeasonal,
                statusNote: template.statusNote,
                lastCheckedAt: template.lastCheckedAt
            ),
        ]
        let syntheticGuide = edition(lifelines: orderedLifelines)
        let syntheticIndex = orderedLifelines.map(LifelineSearchFields.init)
        var orderState = AppState()
        orderState.apply(.setSearchQuery("SHARED-TOKEN"))
        let orderedResults = orderState.fieldGuideResults(in: syntheticGuide, searchIndex: syntheticIndex)
        #expect(orderedResults.visibleLifelines.map(\.id) == ["open-second", "waitlist-fourth", "paused-first", "paused-third"])
        assertSinglePassParity(orderState, in: syntheticGuide, searchIndex: syntheticIndex)

        // Query spanning name ("Beta Open") and tagline ("shared-token") must not match across fields.
        var boundaryState = AppState()
        boundaryState.apply(.setSearchQuery("open shared-token"))
        let boundaryResults = boundaryState.fieldGuideResults(in: syntheticGuide, searchIndex: syntheticIndex)
        #expect(boundaryResults.visibleLifelines.isEmpty)
        #expect(boundaryResults.categoryCounts[nil] == 0)
        assertSinglePassParity(boundaryState, in: syntheticGuide, searchIndex: syntheticIndex)
    }

    @Test("adopting a new edition rebuilds the lifeline search index and category changes preserve slice isolation")
    func adoptRebuildsSearchIndex() async throws {
        let model = launch()
        await model.resume()

        let token = "xylophone-grant-token"
        model.send(.setSearchQuery(token))
        #expect(model.visibleLifelines.isEmpty)
        #expect(model.lifelineCount(for: nil) == 0)
        assertSlicesMatchState(model)

        try await publish { edition in
            var programs = edition["lifelines"] as? [[String: Any]] ?? []
            if !programs.isEmpty {
                programs[0]["tagline"] = "Updated with Xylophone-Grant-Token for testing"
            }
            edition["lifelines"] = programs
        }
        clock.now += 86400
        await model.resume()

        #expect(model.visibleLifelines.count == 1)
        #expect(model.lifelineCount(for: nil) == 1)
        assertSlicesMatchState(model)

        let matchedCategory = try #require(model.visibleLifelines.first?.category)
        let otherCategory = try #require(LifelineCategory.allCases.first { $0 != matchedCategory && $0 != .kidsAtHome })

        let categoryHit = notifiedSlices(of: model) {
            model.send(.selectCategory(otherCategory))
        }
        #expect(categoryHit == ["category", "activeFilterCount", "visibleLifelines"])
        #expect(model.visibleLifelines.isEmpty)
        #expect(model.lifelineCount(for: nil) == 1)
        #expect(model.lifelineCount(for: matchedCategory) == 1)
        assertSlicesMatchState(model)
    }

    @Test("single-pass filtering with pre-lowercased index outperforms multi-pass baseline on 24 and 240 lifelines")
    func singlePassFieldGuideBenchmark() {
        let expandedLifelines: [Lifeline] = (0..<10).flatMap { copy in
            bundled.lifelines.map { program in
                Lifeline(
                    id: "\(program.id)-\(copy)",
                    name: program.name,
                    category: program.category,
                    kidsOnly: program.kidsOnly,
                    tagline: program.tagline,
                    whatItActuallyIs: program.whatItActuallyIs,
                    whoReallyQualifies: program.whoReallyQualifies,
                    theCatch: program.theCatch,
                    applyMinutes: program.applyMinutes,
                    url: program.url,
                    liveStatus: program.liveStatus,
                    statusNote: program.statusNote,
                    lastCheckedAt: program.lastCheckedAt
                )
            }
        }
        let largeGuide = edition(lifelines: expandedLifelines)
        let queries = ["r", "re", "ren", "rent", "m", "me", "med", "medi", ""]
        let timer = ContinuousClock()

        func runPair(guide: Edition, iterations: Int) -> (baseline: Duration, singlePass: Duration) {
            let index = guide.lifelines.map(LifelineSearchFields.init)

            // Verify exact parity once before timing.
            for query in queries {
                var state = AppState()
                state.apply(.setSearchQuery(query))
                assertSinglePassParity(state, in: guide, searchIndex: index)
            }

            var baselineTotal = 0
            let baselineDuration = timer.measure {
                for _ in 0..<iterations {
                    for query in queries {
                        var state = AppState()
                        state.apply(.setSearchQuery(query))
                        baselineTotal &+= state.lifelineCount(for: nil, in: guide)
                        for cat in LifelineCategory.allCases {
                            baselineTotal &+= state.lifelineCount(for: cat, in: guide)
                        }
                        baselineTotal &+= state.lifelines(in: guide).count
                    }
                }
            }

            var singlePassTotal = 0
            let singlePassDuration = timer.measure {
                for _ in 0..<iterations {
                    for query in queries {
                        var state = AppState()
                        state.apply(.setSearchQuery(query))
                        let results = state.fieldGuideResults(in: guide, searchIndex: index)
                        singlePassTotal &+= results.categoryCounts[nil] ?? 0
                        for cat in LifelineCategory.allCases {
                            singlePassTotal &+= results.categoryCounts[cat] ?? 0
                        }
                        singlePassTotal &+= results.visibleLifelines.count
                    }
                }
            }

            #expect(singlePassTotal == baselineTotal)
            return (baselineDuration, singlePassDuration)
        }

        let bundledTiming = runPair(guide: bundled, iterations: 40)
        #expect(bundledTiming.singlePass < bundledTiming.baseline)

        let largeTiming = runPair(guide: largeGuide, iterations: 20)
        #expect(largeTiming.singlePass < largeTiming.baseline)
    }

    // MARK: Share and report

    @Test("a lifeline builds plain share text and a percent-encoded report link")
    func lifelineShareAndReport() throws {
        let program = try #require(bundled.lifelines.first)
        #expect(program.shareText == "\(program.name)\n\(program.tagline)\n\(program.url)")

        let mailto = program.reportMailto
        #expect(mailto.hasPrefix("mailto:\(SiteConfig.editorialContact)?subject="))
        let url = try #require(URL(string: mailto))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["subject"]?.contains(program.name) == true)
        let body = try #require(items["body"])
        #expect(body.contains(program.name))
        #expect(body.contains(program.id))
        #expect(body.contains(program.url))
        #expect(body.contains(program.liveStatus.rawValue))
        #expect(body.contains(program.lastCheckedAt))
    }

    // MARK: Anti-rollback watermark

    private func edition(publishedAt: Date) throws -> Edition {
        var object = try SignedFeed.object(in: "ios/Steadyish/Resources/seed_edition.json")
        let instant = SignedFeed.instant(publishedAt)
        object["published_at"] = instant
        object["edition_date"] = String(instant.prefix(10))
        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(Edition.self, from: data)
    }

    @Test("refuses an older guide even after the cache file is cleared")
    func refusesRollbackAfterCacheEviction() async throws {
        let edition2 = try SignedFeed(publishedAt: clock.now.addingTimeInterval(-3600), key: key)
        await site.serve(.success(edition2.envelope))
        let model = launch()
        await model.resume()
        #expect(model.origin == .downloaded)
        #expect(model.problem == nil)

        try FileManager.default.removeItem(at: folder.url.appending(path: "edition_cache_v1.json"))

        let edition1 = try SignedFeed(publishedAt: clock.now.addingTimeInterval(-3600 * 24), key: key)
        await site.serve(.success(edition1.envelope))

        let relaunched = launch()
        await relaunched.resume()
        #expect(relaunched.problem == .refused)
        #expect(relaunched.edition == bundled)
        #expect(relaunched.origin == .bundled)
        #expect(relaunched.smallPrint(of: .lifelines) == SmallPrint(words: AppCopy.verifyFailed, isNews: true, recovery: .retryGuide))

        await site.serve(.success(edition2.envelope))
        await relaunched.resume()
        #expect(relaunched.problem == nil)
        #expect(relaunched.origin == .downloaded)
        #expect(relaunched.edition == model.edition)
    }

    @Test("a newer bundled guide advances the floor past the saved watermark")
    func upgradedBundleAdvancesWatermarkFloor() async throws {
        try await publish(hoursAgo: 48)
        let model = launch()
        await model.resume()
        #expect(model.origin == .downloaded)

        let upgradedBundled = try edition(publishedAt: clock.now.addingTimeInterval(-3600 * 24))
        try await publish(hoursAgo: 36)
        let upgraded = launch(bundled: upgradedBundled)
        await upgraded.resume()
        #expect(upgraded.edition == upgradedBundled)
        #expect(upgraded.origin == .bundled)
        #expect(upgraded.problem == .refused)

        try await publish(hoursAgo: 1)
        await upgraded.resume()
        #expect(upgraded.problem == nil)
        #expect(upgraded.origin == .downloaded)
        #expect(upgraded.edition.publishedAt == SignedFeed.instant(clock.now.addingTimeInterval(-3600)))
    }

    // MARK: Reset ordering

    private func edition(resets: [ResetItem]) -> Edition {
        Edition(
            format: bundled.format,
            version: bundled.version,
            editionDate: bundled.editionDate,
            publishedAt: bundled.publishedAt,
            weeklyDrop: bundled.weeklyDrop,
            lifelines: bundled.lifelines,
            resets: resets,
            shieldScripts: bundled.shieldScripts,
            stillUsPrompts: bundled.stillUsPrompts,
            crisisHelplines: bundled.crisisHelplines,
            retiredIds: bundled.retiredIds
        )
    }

    private func reset(id: String, durationSeconds: Int) -> ResetItem {
        let base = bundled.resets[0]
        return ResetItem(
            id: id,
            situation: base.situation,
            title: base.title,
            subtitle: base.subtitle,
            durationSeconds: durationSeconds,
            evidenceMechanism: base.evidenceMechanism,
            skepticNote: base.skepticNote,
            citationUrl: base.citationUrl,
            hapticPattern: base.hapticPattern,
            audio: base.audio,
            transcript: base.transcript
        )
    }

    @Test("resets(in:) keeps favorites first, breaks ties by edition order, and filters to two minutes")
    func resetOrdering() {
        let guide = edition(resets: [
            reset(id: "first-120", durationSeconds: 120),
            reset(id: "long-pinned", durationSeconds: 180),
            reset(id: "short-90-a", durationSeconds: 90),
            reset(id: "short-pinned", durationSeconds: 100),
            reset(id: "short-90-b", durationSeconds: 90),
            reset(id: "quick-65", durationSeconds: 65),
        ])
        var state = AppState()
        state.apply(.toggleFavoriteReset("long-pinned"))
        state.apply(.toggleFavoriteReset("short-pinned"))

        #expect(
            state.resets(in: guide).map(\.id)
                == ["long-pinned", "short-pinned", "first-120", "short-90-a", "short-90-b", "quick-65"]
        )
        state.apply(.selectResetOrder(.shortestFirst))
        #expect(
            state.resets(in: guide).map(\.id)
                == ["long-pinned", "short-pinned", "quick-65", "short-90-a", "short-90-b", "first-120"]
        )
        state.apply(.selectResetOrder(.twoMinutesOrLess))
        #expect(
            state.resets(in: guide).map(\.id)
                == ["short-pinned", "quick-65", "short-90-a", "short-90-b", "first-120"]
        )
    }

    @Test("twoMinutesOrLess falls back to shortestFirst when no reset is at or under 120 seconds")
    func resetOrderingFallback() {
        let guide = edition(resets: [
            reset(id: "long-180", durationSeconds: 180),
            reset(id: "pinned-150", durationSeconds: 150),
            reset(id: "mid-130-a", durationSeconds: 130),
            reset(id: "mid-130-b", durationSeconds: 130),
        ])
        var state = AppState()
        state.apply(.toggleFavoriteReset("pinned-150"))
        state.apply(.selectResetOrder(.twoMinutesOrLess))

        #expect(
            state.resets(in: guide).map(\.id)
                == ["pinned-150", "mid-130-a", "mid-130-b", "long-180"]
        )
    }

    // MARK: Shield script drafts

    @Test("script drafts stay in memory during the session and never persist to disk")
    func scriptDraftsStayTransient() async throws {
        let model = launch()
        await model.resume()
        let script = try #require(model.edition.shieldScripts.first { $0.body.contains("[Day]") })

        model.startEditingScript(script)
        #expect(model.isEditingScript(script.id))
        #expect(model.scriptDraft(for: script.id) == FilledScript(body: script.body, values: [:]).text)

        let custom = "Custom note for [Day]"
        model.updateScriptDraft(custom, for: script.id)
        model.send(.selectTab(.lifelines))
        model.send(.selectTab(.shield))
        #expect(model.isEditingScript(script.id))
        #expect(model.scriptDraft(for: script.id) == custom)

        await model.flushPersonal()

        let relaunched = launch()
        await relaunched.resume()
        #expect(relaunched.scriptDraft(for: script.id) == nil)
        #expect(!relaunched.isEditingScript(script.id))
    }

    @Test("Blanks updates refresh unaltered drafts and fill remaining placeholders in customized drafts")
    func blanksSyncIntoActiveDrafts() async throws {
        let model = launch()
        await model.resume()
        let script = try #require(
            model.edition.shieldScripts.first {
                $0.body.contains("[Partner]") && $0.body.contains("[Day]")
            }
        )

        // Unaltered draft refreshes in full when Blanks change or clear.
        model.send(.setFillValue(.partner, "Sam"))
        model.startEditingScript(script)
        let beforeDay = FilledScript(body: script.body, values: [.partner: "Sam"]).text
        #expect(model.scriptDraft(for: script.id) == beforeDay)

        model.send(.setFillValue(.day, "Tuesday"))
        let withDay = FilledScript(body: script.body, values: [.partner: "Sam", .day: "Tuesday"]).text
        #expect(model.scriptDraft(for: script.id) == withDay)
        #expect(ScriptFill.remainingTokens(in: try #require(model.scriptDraft(for: script.id))).isEmpty)

        model.send(.clearFillValues)
        #expect(model.scriptDraft(for: script.id) == script.body)

        // Customized draft preserves edits while replacing remaining placeholders.
        let customized = "Quick note about [Partner] before [Day]."
        model.updateScriptDraft(customized, for: script.id)
        model.send(.setFillValue(.partner, "Sam"))
        #expect(model.scriptDraft(for: script.id) == "Quick note about Sam before [Day].")
        #expect(ScriptFill.remainingTokens(in: try #require(model.scriptDraft(for: script.id))) == [.day])

        model.send(.setFillValue(.day, "Friday"))
        #expect(model.scriptDraft(for: script.id) == "Quick note about Sam before Friday.")
        #expect(ScriptFill.remainingTokens(in: try #require(model.scriptDraft(for: script.id))).isEmpty)
    }

    @Test("finishEditingScript keeps customized drafts, drops unmodified drafts, and resetScriptDraft reverts")
    func finishAndResetScriptDrafts() async throws {
        let model = launch()
        await model.resume()
        let script = try #require(model.edition.shieldScripts.first)

        // Finishing without edits drops the redundant draft.
        model.startEditingScript(script)
        model.finishEditingScript(script)
        #expect(!model.isEditingScript(script.id))
        #expect(model.scriptDraft(for: script.id) == nil)

        // Finishing with custom edits keeps the draft outside edit mode.
        model.startEditingScript(script)
        model.updateScriptDraft("Short custom message.", for: script.id)
        model.finishEditingScript(script)
        #expect(!model.isEditingScript(script.id))
        #expect(model.scriptDraft(for: script.id) == "Short custom message.")

        // Re-entering edit mode resumes the saved draft.
        model.startEditingScript(script)
        #expect(model.isEditingScript(script.id))
        #expect(model.scriptDraft(for: script.id) == "Short custom message.")

        // Resetting clears both edit mode and draft.
        model.resetScriptDraft(script.id)
        #expect(!model.isEditingScript(script.id))
        #expect(model.scriptDraft(for: script.id) == nil)
    }

    @Test("ScriptFill.isBlank identifies empty and whitespace-only drafts")
    func emptyDraftGuard() {
        #expect(ScriptFill.isBlank(""))
        #expect(ScriptFill.isBlank("   \n\t  "))
        #expect(!ScriptFill.isBlank("Hi"))
    }
}
