import CryptoKit
import Foundation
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
    final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    init() throws {
        folder = try ScratchFolder()
        bundled = try bundledEdition()
        defaults = try #require(UserDefaults(suiteName: folder.url.lastPathComponent))
    }

    /// A fresh start of the app over the same files.
    private func launch(
        store: LocalStore? = nil,
        saveDelay: Duration = .milliseconds(350)
    ) -> AppModel {
        let clock = clock
        let time = clock.now
        return AppModel(
            bundled: bundled,
            fetcher: EditionFetcher(
                loader: site,
                verifier: EditionVerifier(
                    trustedKeys: [SignedFeed.keyID: key.publicKey.rawRepresentation]
                ),
                folder: folder.url,
                now: { time }
            ),
            store: store ?? LocalStore(folder: folder.url.appending(path: "Steadyish")),
            comfortStore: ComfortStore(defaults: defaults),
            motor: motor,
            speaker: speaker,
            saveDelay: saveDelay,
            now: { clock.now }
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
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: AppCopy.offlineCached, isNews: true))
        await site.serve(.success(Data("<html>".utf8)))
        await model.resume()
        #expect(model.smallPrint(of: .lifelines) == SmallPrint(words: AppCopy.verifyFailed, isNews: true))
        #expect(model.edition == good)

        try await publish()
        await model.resume()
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
        model.send(.editUrgent(slot: 0, text: "Call the school"))
        model.send(.setPalette(.evening))
        await model.flushPersonal()
        #expect(model.isKeeping)
        #expect(model.smallPrint(of: .shield) == SmallPrint(words: UIText.staysHere))

        let later = launch()
        #expect(later.state.comfort.palette == .evening)
        await later.resume()
        #expect(later.state.personal == model.state.personal)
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

    @Test("admits it when nothing can be saved")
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
        #expect(model.smallPrint(of: .shield) == SmallPrint(words: UIText.notKept, isNews: true))
        #expect(model.state.personal.triage.delegate.text == "Dog walk")

        // Once room is back, a newer save restores isKeeping.
        try FileManager.default.removeItem(at: path)
        model.send(.editDelegate("Dog walk at 4"))
        await model.flushPersonal()
        #expect(model.isKeeping)
        #expect(model.smallPrint(of: .shield) == SmallPrint(words: UIText.staysHere))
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
        #expect(!FileManager.default.fileExists(atPath: store.file.path))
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
        #expect(!FileManager.default.fileExists(atPath: store.file.path))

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
        #expect(!FileManager.default.fileExists(atPath: store.file.path))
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

    @Test("the pacer and the voice take turns")
    func takeTurns() async {
        let model = launch()
        await model.resume()
        let reset = voiced(model)
        model.open(reset)
        model.stone.startWithoutHolding()
        model.player.readAloud(reset)
        #expect(model.stone.stage == .paused)
        model.stone.press()
        #expect(model.player.stage(for: reset) == .paused)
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
}
