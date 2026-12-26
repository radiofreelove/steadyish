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
    private func launch() -> AppModel {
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
            store: LocalStore(folder: folder.url.appending(path: "Steadyish")),
            comfortStore: ComfortStore(defaults: defaults),
            motor: motor,
            speaker: speaker,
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

    @Test("manual refresh bypasses the six-hour window")
    func manualRefreshBypassesWindow() async throws {
        try await publish(hoursAgo: 2)
        let model = launch()
        await model.resume()
        #expect(await site.requests.count == 1)
        #expect(model.origin == .downloaded)
        #expect(!model.needsGuideRefresh)

        clock.now += 3600
        try await publish(hoursAgo: 1.5) { $0["weekly_drop"] = try SignedFeed.weeklyDrop() }
        await model.refreshNow()
        #expect(await site.requests.count == 2)
        #expect(!model.edition.weeklyDrop.isEmpty)
        #expect(model.origin == .downloaded)
        #expect(model.problem == nil)
        #expect(!model.needsGuideRefresh)
    }

    @Test("manual refresh recovers from offline and refused states")
    func manualRefreshRecoversFromProblems() async throws {
        await site.serve(.failure(URLError(.notConnectedToInternet)))
        let model = launch()
        #expect(model.needsGuideRefresh)
        await model.resume()
        #expect(model.origin == .bundled)
        #expect(model.problem == .offline)
        #expect(model.needsGuideRefresh)

        await site.serve(.success(Data("<html>".utf8)))
        await model.refreshNow()
        #expect(model.origin == .bundled)
        #expect(model.problem == .refused)
        #expect(model.needsGuideRefresh)

        try await publish { $0["weekly_drop"] = try SignedFeed.weeklyDrop() }
        await model.refreshNow()
        #expect(model.origin == .downloaded)
        #expect(model.problem == nil)
        #expect(!model.needsGuideRefresh)
        #expect(!model.edition.weeklyDrop.isEmpty)

        await site.serve(.failure(URLError(.notConnectedToInternet)))
        await model.refreshNow()
        #expect(model.origin == .downloaded)
        #expect(model.problem == .offline)
        #expect(model.needsGuideRefresh)

        try await publish(hoursAgo: 0.5)
        await model.refreshNow()
        #expect(model.origin == .downloaded)
        #expect(model.problem == nil)
        #expect(!model.needsGuideRefresh)
    }

    @Test("manual refresh loads saved cache before fetching")
    func manualRefreshLoadsSavedCache() async throws {
        try await publish { $0["weekly_drop"] = try SignedFeed.weeklyDrop() }
        let first = launch()
        await first.resume()

        await site.serve(.failure(URLError(.notConnectedToInternet)))
        let later = launch()
        await later.refreshNow()
        #expect(later.edition == first.edition)
        #expect(later.origin == .downloaded)
        #expect(later.problem == .offline)
        #expect(later.needsGuideRefresh)
    }

    @Test("manual refresh deduplicates concurrent calls")
    func manualRefreshDeduplicates() async throws {
        try await publish()
        await site.hold()
        let model = launch()
        async let first: Void = model.refreshNow()
        while await site.requests.isEmpty { await Task.yield() }
        #expect(model.isRefreshing)
        await model.refreshNow()
        await model.resume()
        #expect(await site.requests.count == 1)
        await site.release()
        await first
        #expect(!model.isRefreshing)
        #expect(await site.requests.count == 1)
        #expect(model.origin == .downloaded)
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
        let model = launch()
        await model.resume()
        #expect(store.load() == .locked)

        try FileManager.default.removeItem(at: store.file)
        var personal = PersonalState()
        personal.savedLifelines = ["kesem"]
        try store.save(personal)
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
        #expect(!model.isKeeping)
        #expect(model.smallPrint(of: .shield) == SmallPrint(words: UIText.notKept, isNews: true))
        #expect(model.state.personal.triage.delegate.text == "Dog walk")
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
