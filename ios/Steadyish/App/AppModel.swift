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

    @ObservationIgnored private(set) var state = AppState()
    private(set) var tab = AppTab.lifelines
    private(set) var comfort = ComfortSettings()
    private(set) var retiredNotice = 0
    private(set) var category: LifelineCategory?
    private(set) var includeKids = false
    private(set) var savedLifelines: [String] = []
    private(set) var savedLifelineIDs: Set<String> = []
    private(set) var readDrops: [String] = []
    private(set) var isCaughtUp = false
    private(set) var favoriteResets: [String] = []
    private(set) var favoriteResetIDs: Set<String> = []
    private(set) var triage = TriageCard()
    private(set) var clearedTriage: TriageCard?
    private(set) var fillValues: [ScriptToken: String] = [:]
    private(set) var categories: [LifelineCategory] = []
    private(set) var visibleLifelines: [Lifeline] = []
    private(set) var savedLifelineItems: [Lifeline] = []
    private(set) var orderedResets: [ResetItem] = []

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
    @ObservationIgnored private var isRefreshing = false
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
        syncSlices(from: state, editionChanged: true)
        stone.onStart = { [weak self] in self?.player.pause() }
        player.onStart = { [weak self] in self?.stone.pause() }
    }

    // MARK: Events

    func send(_ event: AppEvent) {
        apply(event, editionChanged: false)
    }

    private func apply(_ event: AppEvent, editionChanged: Bool) {
        let before = state
        state.apply(event)
        syncSlices(from: state, editionChanged: editionChanged)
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
        apply(
            .applyEdition(dropIDs: edition.weeklyDrop.map(\.id), retiredIDs: edition.retiredIds),
            editionChanged: true
        )
        if let open = openReset {
            if let same = edition.resets.first(where: { $0.id == open.id }) {
                openReset = same
            } else {
                closeReset()
            }
        }
        await fetcher.keepOnly(edition.resets.compactMap(\.audio))
    }

    // MARK: Files

    private func readPersonal() {
        guard !hasReadFiles else { return }
        switch store.load() {
        case .locked: return
        case .empty: break
        case .found(let personal):
            state.personal = personal
            syncSlices(from: state, editionChanged: false)
        }
        hasReadFiles = true
    }

    // MARK: Slices

    private func syncSlices(from next: AppState, editionChanged: Bool = false) {
        if tab != next.tab { tab = next.tab }
        if comfort != next.comfort { comfort = next.comfort }
        if retiredNotice != next.retiredNotice { retiredNotice = next.retiredNotice }

        let categoryChanged = category != next.category
        if categoryChanged { category = next.category }

        let includeKidsChanged = includeKids != next.personal.includeKids
        if includeKidsChanged { includeKids = next.personal.includeKids }

        let savedLifelinesChanged = savedLifelines != next.personal.savedLifelines
        if savedLifelinesChanged {
            savedLifelines = next.personal.savedLifelines
            let nextSavedIDs = Set(next.personal.savedLifelines)
            if savedLifelineIDs != nextSavedIDs { savedLifelineIDs = nextSavedIDs }
        }

        let readDropsChanged = readDrops != next.personal.readDrops
        if readDropsChanged { readDrops = next.personal.readDrops }

        let favoriteResetsChanged = favoriteResets != next.personal.favoriteResets
        if favoriteResetsChanged {
            favoriteResets = next.personal.favoriteResets
            let nextFavoriteIDs = Set(next.personal.favoriteResets)
            if favoriteResetIDs != nextFavoriteIDs { favoriteResetIDs = nextFavoriteIDs }
        }

        if triage != next.personal.triage { triage = next.personal.triage }
        if clearedTriage != next.clearedTriage { clearedTriage = next.clearedTriage }
        if fillValues != next.personal.fillValues { fillValues = next.personal.fillValues }

        if includeKidsChanged || editionChanged {
            let nextCategories = next.categories
            if categories != nextCategories { categories = nextCategories }
        }
        if includeKidsChanged || categoryChanged || editionChanged {
            let nextVisibleLifelines = next.lifelines(in: edition)
            if visibleLifelines != nextVisibleLifelines { visibleLifelines = nextVisibleLifelines }
        }
        if savedLifelinesChanged || editionChanged {
            let nextSavedLifelineItems = next.savedLifelines(in: edition)
            if savedLifelineItems != nextSavedLifelineItems { savedLifelineItems = nextSavedLifelineItems }
        }
        if favoriteResetsChanged || editionChanged {
            let nextOrderedResets = next.resets(in: edition)
            if orderedResets != nextOrderedResets { orderedResets = nextOrderedResets }
        }
        if readDropsChanged || editionChanged {
            let nextCaughtUp = next.isCaughtUp(with: edition)
            if isCaughtUp != nextCaughtUp { isCaughtUp = nextCaughtUp }
        }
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
