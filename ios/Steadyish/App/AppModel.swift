import Foundation
import Observation

/// The five sheets.
enum AppSheet: String, CaseIterable, Identifiable, Sendable {
    case comfort, about, crisis, saved, glossary

    var id: Self { self }
}

/// A line about where something comes from, or where it stays.
struct SmallPrint: Equatable, Sendable {
    let words: String
    /// Whether something went wrong. Then it is no small print any more.
    var isNews = false
}

/// Holds the app's one state and connects it to files, network, motor and sound.
///
/// Decisions about content and personal lists live in `AppState`, which the
/// shared test vectors cover. This class only carries them out.
@MainActor
@Observable
final class AppModel {
    enum Origin: Sendable { case bundled, downloaded }

    enum AudioPreloadState: Equatable, Sendable {
        case idle
        case downloading(completed: Int, total: Int)
        case failed(downloaded: Int, total: Int)
    }

    private(set) var state = AppState()
    private(set) var edition: Edition
    private(set) var origin = Origin.bundled
    private(set) var problem: FetchProblem?
    private(set) var openReset: ResetItem?
    private(set) var clipBytes = 0
    private(set) var cachedClipCount = 0
    private(set) var audioPreload = AudioPreloadState.idle
    /// False once a save fails, which means the device is full.
    private(set) var isKeeping = true
    var sheet: AppSheet?

    let stone: PocketStoneEngine
    let player: AudioPlayerService

    @ObservationIgnored private var watermark: Watermark
    @ObservationIgnored private var fetchedAt: Date?
    @ObservationIgnored private var hasReadFiles = false
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var preloadTask: Task<Void, Never>?
    @ObservationIgnored private let fetcher: EditionFetcher
    @ObservationIgnored private let store: LocalStore
    @ObservationIgnored private let comfortStore: ComfortStore
    @ObservationIgnored private let now: @MainActor () -> Date

    private static let freshFor: TimeInterval = 6 * 3600

    init(
        bundled: Edition,
        fetcher: EditionFetcher,
        store: LocalStore,
        comfortStore: ComfortStore,
        motor: any HapticMotor,
        speaker: any SoundSystem,
        now: @escaping @MainActor () -> Date = { .now },
        keepAwake: @escaping @MainActor (Bool) -> Void = { _ in }
    ) {
        edition = bundled
        self.fetcher = fetcher
        self.store = store
        self.comfortStore = comfortStore
        self.now = now
        watermark = Watermark(
            publishedAt: WireRules.date(fromInstant: bundled.publishedAt) ?? .distantPast,
            payloadSHA256: ""
        )
        let start = ContinuousClock.now
        let elapsed: @MainActor () -> Duration = { ContinuousClock.now - start }
        stone = PocketStoneEngine(
            pattern: bundled.resets[0].hapticPattern,
            motor: motor,
            now: elapsed,
            keepAwake: keepAwake
        )
        player = AudioPlayerService(clips: fetcher, speaker: speaker, now: elapsed)
        state.comfort = comfortStore.load()
        stone.onStart = { [weak self] in self?.player.pause() }
        player.onStart = { [weak self] in self?.stone.pause() }
    }

    // MARK: Events

    func send(_ event: AppEvent) {
        let before = state
        state.apply(event)
        if state.comfort != before.comfort { comfortStore.save(state.comfort) }
        if state.personal != before.personal { savePersonal() }
    }

    func open(_ reset: ResetItem) {
        stone.load(reset.hapticPattern)
        openReset = reset
    }

    func closeReset() {
        player.stop()
        stone.rewind()
        openReset = nil
    }

    var totalClipCount: Int {
        edition.resets.compactMap(\.audio).count
    }

    func measureClips() async {
        clipBytes = await fetcher.clipBytes()
        cachedClipCount = await fetcher.cachedCount(of: edition.resets.compactMap(\.audio))
    }

    func clearClips() async {
        cancelAudioDownload()
        player.stop()
        await fetcher.clearClips()
        audioPreload = .idle
        await measureClips()
    }

    @discardableResult
    func downloadAllClips() -> Task<Void, Never>? {
        guard preloadTask == nil else { return preloadTask }
        let clips = edition.resets.compactMap(\.audio)
        guard !clips.isEmpty else { return nil }
        audioPreload = .downloading(completed: cachedClipCount, total: clips.count)
        let task = Task {
            let result = await fetcher.downloadAll(clips) { [weak self] progress in
                await self?.updatePreloadProgress(progress)
            }
            await finishPreload(result)
        }
        preloadTask = task
        return task
    }

    func cancelAudioDownload() {
        preloadTask?.cancel()
        preloadTask = nil
        if case .downloading = audioPreload {
            audioPreload = .idle
        }
    }

    func hasClip(of reset: ResetItem) async -> Bool {
        guard let audio = reset.audio else { return false }
        return await fetcher.hasClip(audio)
    }

    private func updatePreloadProgress(_ progress: EditionFetcher.BatchProgress) async {
        guard preloadTask != nil else { return }
        audioPreload = .downloading(completed: progress.completed, total: progress.total)
        clipBytes = await fetcher.clipBytes()
        cachedClipCount = progress.completed
    }

    private func finishPreload(_ result: EditionFetcher.BatchResult) async {
        preloadTask = nil
        await measureClips()
        if result.wasCancelled {
            audioPreload = .idle
        } else if result.failed > 0 {
            audioPreload = .failed(downloaded: result.downloaded, total: result.total)
        } else {
            audioPreload = .idle
        }
    }

    // MARK: Coming and going

    /// The app is on screen: read what the device holds, then look for news.
    func resume() async {
        readPersonal()
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        if fetchedAt == nil, let saved = await fetcher.saved(after: watermark) {
            fetchedAt = saved.fetchedAt
            await adopt(saved.guide)
        }
        if isDue { await refresh() }
    }

    /// The app left the screen. The motor cannot run there, a voice can.
    func leaveScreen() {
        stone.pause()
    }

    // MARK: Small print

    /// The line that goes with a part of the app.
    func smallPrint(of tab: AppTab) -> SmallPrint {
        switch tab {
        case .lifelines: whereItComesFrom
        case .resets: SmallPrint(words: UIText.noScore)
        case .shield: whereItStays
        }
    }

    private var whereItComesFrom: SmallPrint {
        switch (problem, origin) {
        case (.missing, _), (.refused, _): SmallPrint(words: AppCopy.verifyFailed, isNews: true)
        case (.offline, .downloaded): SmallPrint(words: AppCopy.offlineCached, isNews: true)
        case (_, .bundled): SmallPrint(words: UIText.bundledGuide)
        case (nil, .downloaded): SmallPrint(words: UIText.editionOf.filling(longDay(edition.editionDate)))
        }
    }

    /// What people type stays on the device, unless there is no room for it.
    private var whereItStays: SmallPrint {
        isKeeping ? SmallPrint(words: UIText.staysHere) : SmallPrint(words: UIText.notKept, isNews: true)
    }

    // MARK: The guide

    private var isDue: Bool {
        guard let fetchedAt else { return true }
        return !(0..<Self.freshFor).contains(now().timeIntervalSince(fetchedAt))
    }

    private func refresh() async {
        do {
            let guide = try await fetcher.refresh(after: watermark)
            fetchedAt = now()
            problem = nil
            await adopt(guide)
        } catch {
            problem = error
        }
    }

    private func adopt(_ guide: VerifiedEdition) async {
        watermark = guide.watermark
        edition = guide.edition
        origin = .downloaded
        send(.applyEdition(dropIDs: edition.weeklyDrop.map(\.id), retiredIDs: edition.retiredIds))
        if let open = openReset {
            if let same = edition.resets.first(where: { $0.id == open.id }) {
                openReset = same
            } else {
                closeReset()
            }
        }
        await fetcher.keepOnly(edition.resets.compactMap(\.audio))
        await measureClips()
    }

    // MARK: Files

    private func readPersonal() {
        guard !hasReadFiles else { return }
        switch store.load() {
        case .locked: return
        case .empty: break
        case .found(let personal): state.personal = personal
        }
        hasReadFiles = true
    }

    private func savePersonal() {
        guard hasReadFiles else { return }
        do {
            try store.save(state.personal)
            isKeeping = true
        } catch {
            isKeeping = false
        }
    }
}

/// A wire date the way the reader writes dates. The day never shifts with the
/// time zone.
func longDay(_ date: String, locale: Locale = .current) -> String {
    let day = Date.ISO8601FormatStyle().year().month().day()
    guard let parsed = try? day.parse(String(date.prefix(10))) else { return date }
    var style = Date.FormatStyle(locale: locale).month(.wide).day().year()
    style.timeZone = .gmt
    return parsed.formatted(style)
}
