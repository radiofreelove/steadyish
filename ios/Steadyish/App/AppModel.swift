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

    private(set) var state = AppState()
    private(set) var edition: Edition
    private(set) var origin = Origin.bundled
    private(set) var problem: FetchProblem?
    private(set) var openReset: ResetItem?
    private(set) var clipBytes = 0
    /// False once a save fails, which means the device is full.
    private(set) var isKeeping = true
    var sheet: AppSheet?

    let stone: PocketStoneEngine
    let player: AudioPlayerService

    @ObservationIgnored private var watermark: Watermark
    @ObservationIgnored private var fetchedAt: Date?
    @ObservationIgnored private var hasReadFiles = false
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var pendingPersonal: PersonalState?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var inFlightSaveTask: Task<Void, Never>?
    @ObservationIgnored private var saveGeneration: UInt64 = 0
    @ObservationIgnored private var appliedSaveGeneration: UInt64 = 0
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private let fetcher: EditionFetcher
    @ObservationIgnored private let store: LocalStore
    @ObservationIgnored private let comfortStore: ComfortStore
    @ObservationIgnored private let saveDelay: Duration
    @ObservationIgnored private let now: @MainActor () -> Date

    private static let freshFor: TimeInterval = 6 * 3600

    init(
        bundled: Edition,
        fetcher: EditionFetcher,
        store: LocalStore,
        comfortStore: ComfortStore,
        motor: any HapticMotor,
        speaker: any SoundSystem,
        saveDelay: Duration = .milliseconds(350),
        now: @escaping @MainActor () -> Date = { .now },
        keepAwake: @escaping @MainActor (Bool) -> Void = { _ in }
    ) {
        edition = bundled
        self.fetcher = fetcher
        self.store = store
        self.comfortStore = comfortStore
        self.saveDelay = saveDelay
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
        if state.personal != before.personal { scheduleSave() }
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

    func measureClips() async {
        clipBytes = await fetcher.clipBytes()
    }

    func clearClips() async {
        player.stop()
        await fetcher.clearClips()
        await measureClips()
    }

    func hasClip(of reset: ResetItem) async -> Bool {
        guard let audio = reset.audio else { return false }
        return await fetcher.hasClip(audio)
    }

    // MARK: Coming and going

    /// The app is on screen: read what the device holds, then look for news.
    func resume() async {
        await readPersonal()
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
    }

    /// Cancels any pending save delay and writes the latest personal state right away.
    func flushPersonal() async {
        debounceTask?.cancel()
        debounceTask = nil
        while pendingPersonal != nil {
            await persistPending()
        }
        if let inFlightSaveTask {
            await inFlightSaveTask.value
        }
    }

    // MARK: Files

    private func readPersonal() async {
        guard !hasReadFiles else { return }
        if let readTask {
            await readTask.value
            return
        }
        let store = self.store
        let task = Task { @MainActor [weak self] in
            let loaded = await store.load()
            guard let self else { return }
            defer { self.readTask = nil }
            switch loaded {
            case .locked: return
            case .empty: break
            case .found(let personal): self.state.personal = personal
            }
            self.hasReadFiles = true
        }
        readTask = task
        await task.value
    }

    private func scheduleSave() {
        guard hasReadFiles else { return }
        pendingPersonal = state.personal
        debounceTask?.cancel()
        let delay = saveDelay
        debounceTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.debounceTask = nil
            await self.persistPending()
        }
    }

    private func persistPending() async {
        guard hasReadFiles, let snapshot = pendingPersonal else { return }
        pendingPersonal = nil
        saveGeneration &+= 1
        let generation = saveGeneration
        let store = self.store
        let task = Task { @MainActor [weak self] in
            let kept: Bool
            do {
                try await store.save(snapshot)
                kept = true
            } catch {
                kept = false
            }
            guard let self else { return }
            if generation > self.appliedSaveGeneration {
                self.appliedSaveGeneration = generation
                self.isKeeping = kept
            }
        }
        inFlightSaveTask = task
        await task.value
        if saveGeneration == generation {
            inFlightSaveTask = nil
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
