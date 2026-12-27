import Foundation
import Observation

/// The five sheets.
enum AppSheet: String, CaseIterable, Identifiable, Sendable {
    case comfort, about, crisis, saved, glossary

    var id: Self { self }
}

/// A line about where something comes from, or where it stays.
struct SmallPrint: Equatable, Sendable {
    /// What the reader can do right here when something went wrong.
    enum Recovery: Equatable, Sendable {
        case retryGuide
        case openComfort
    }

    let words: String
    /// Whether something went wrong. Then it is no small print any more.
    var isNews = false
    var recovery: Recovery?
}

/// Holds the app's one state and connects it to files, network, motor and sound.
///
/// Decisions about content and personal lists live in `AppState`, which the
/// shared test vectors cover. This class only carries them out.
@MainActor
@Observable
final class AppModel {
    enum Origin: Sendable { case bundled, downloaded }
    private enum ActiveControl { case stone, audio }

    @ObservationIgnored private(set) var state = AppState()
    private(set) var tab = AppTab.lifelines
    private(set) var comfort = ComfortSettings()
    private(set) var retiredNotice = 0
    private(set) var category: LifelineCategory?
    private(set) var resetOrder = ResetOrder.all
    private(set) var searchQuery = ""
    private(set) var openOnly = false
    private(set) var maxApplyTime = ApplyTimeFilter.any
    private(set) var savedStatusFilter: LifelineProgress?
    private(set) var includeKids = false
    private(set) var savedLifelines: [String] = []
    private(set) var savedLifelineIDs: Set<String> = []
    private(set) var lifelineProgress: [String: LifelineProgress] = [:]
    private(set) var lifelineNotes: [String: String] = [:]
    private(set) var readDrops: [String] = []
    private(set) var isCaughtUp = false
    private(set) var favoriteResets: [String] = []
    private(set) var favoriteResetIDs: Set<String> = []
    private(set) var triage = TriageCard()
    private(set) var clearedTriage: TriageCard?
    private(set) var removedLifeline: RemovedLifeline?
    private(set) var fillValues: [ScriptToken: String] = [:]
    /// Transient per-script text drafts kept in memory for this session. Never persisted.
    private(set) var scriptDrafts: [String: String] = [:]
    /// Script IDs currently open in inline edit mode. Never persisted.
    private(set) var editingScriptIDs: Set<String> = []
    private(set) var categories: [LifelineCategory] = []
    private(set) var categoryCounts: [LifelineCategory?: Int] = [:]
    private(set) var openLifelineCount = 0
    private(set) var scopedLifelineCount = 0
    private(set) var activeFilterCount = 0
    private(set) var visibleLifelines: [Lifeline] = []
    private(set) var savedLifelineItems: [Lifeline] = []
    private(set) var filteredSavedLifelineItems: [Lifeline] = []
    private(set) var savedStatusCounts: [LifelineProgress?: Int] = [:]
    private(set) var orderedResets: [ResetItem] = []

    private(set) var edition: Edition
    private(set) var origin = Origin.bundled
    private(set) var problem: FetchProblem?
    private(set) var openReset: ResetItem?
    private(set) var clipBytes = 0
    /// False once a save fails, which means the device is full.
    private(set) var isKeeping = true
    /// True while the app is checking for a newer guide.
    private(set) var isRefreshing = false
    var sheet: AppSheet? {
        didSet {
            if sheet != nil { pauseForSheet() }
            if oldValue == .saved && sheet != .saved { send(.dismissRemovedLifeline) }
        }
    }

    let stone: PocketStoneEngine
    let player: AudioPlayerService

    @ObservationIgnored private var lifelineSearchIndex: [LifelineSearchFields]
    @ObservationIgnored private var lastActiveControl: ActiveControl?
    @ObservationIgnored private var watermark: Watermark
    @ObservationIgnored private var fetchedAt: Date?
    @ObservationIgnored private var hasReadFiles = false
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var pendingPersonal: PersonalState?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var inFlightSaveTask: Task<Void, Never>?
    @ObservationIgnored private var saveGeneration: UInt64 = 0
    @ObservationIgnored private var appliedSaveGeneration: UInt64 = 0
    @ObservationIgnored private let fetcher: EditionFetcher
    @ObservationIgnored private let store: LocalStore
    @ObservationIgnored private let watermarkStore: WatermarkStore
    @ObservationIgnored private let comfortStore: ComfortStore
    @ObservationIgnored private let saveDelay: Duration
    @ObservationIgnored private let now: @MainActor () -> Date

    private static let freshFor: TimeInterval = 6 * 3600

    init(
        bundled: Edition,
        fetcher: EditionFetcher,
        store: LocalStore,
        watermarkStore: WatermarkStore = WatermarkStore(),
        comfortStore: ComfortStore,
        motor: any HapticMotor,
        speaker: any SoundSystem,
        saveDelay: Duration = .milliseconds(350),
        now: @escaping @MainActor () -> Date = { .now },
        keepAwake: @escaping @MainActor (Bool) -> Void = { _ in }
    ) {
        edition = bundled
        lifelineSearchIndex = bundled.lifelines.map(LifelineSearchFields.init)
        self.fetcher = fetcher
        self.store = store
        self.watermarkStore = watermarkStore
        self.comfortStore = comfortStore
        self.saveDelay = saveDelay
        self.now = now
        let bundledWatermark = Watermark(
            publishedAt: WireRules.date(fromInstant: bundled.publishedAt) ?? .distantPast,
            payloadSHA256: ""
        )
        if let savedWatermark = watermarkStore.load(),
           savedWatermark.publishedAt >= bundledWatermark.publishedAt {
            watermark = savedWatermark
        } else {
            watermark = bundledWatermark
        }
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
        stone.hapticsEnabled = state.comfort.hapticsEnabled
        syncSlices(from: state, editionChanged: true)
        stone.onStart = { [weak self] in
            self?.lastActiveControl = .stone
            self?.player.pause()
        }
        player.onStart = { [weak self] in
            self?.lastActiveControl = .audio
            self?.stone.pause(announce: false)
        }
    }

    // MARK: Events

    func send(_ event: AppEvent) {
        apply(event, editionChanged: false)
    }

    func lifelineCount(for category: LifelineCategory?) -> Int {
        categoryCounts[category] ?? 0
    }

    func savedLifelineCount(for progress: LifelineProgress?) -> Int {
        savedStatusCounts[progress] ?? 0
    }

    private func apply(_ event: AppEvent, editionChanged: Bool) {
        let before = state
        state.apply(event)
        if state.openOnly, state.openLifelineCount(in: edition) == 0 {
            state.apply(.setOpenOnly(false))
        }
        if state.personal.fillValues != before.personal.fillValues {
            syncScriptDrafts(from: before.personal.fillValues, to: state.personal.fillValues)
        }
        syncSlices(from: state, editionChanged: editionChanged)
        if state.comfort != before.comfort { comfortStore.save(state.comfort) }
        if state.personal != before.personal { scheduleSave() }
    }

    // MARK: Shield script drafts

    func scriptDraft(for scriptID: String) -> String? {
        scriptDrafts[scriptID]
    }

    func isEditingScript(_ scriptID: String) -> Bool {
        editingScriptIDs.contains(scriptID)
    }

    func startEditingScript(_ script: ShieldScript) {
        if scriptDrafts[script.id] == nil {
            scriptDrafts[script.id] = FilledScript(body: script.body, values: fillValues).text
        }
        editingScriptIDs.insert(script.id)
    }

    func updateScriptDraft(_ text: String, for scriptID: String) {
        guard scriptDrafts[scriptID] != text else { return }
        scriptDrafts[scriptID] = text
    }

    func finishEditingScript(_ script: ShieldScript) {
        editingScriptIDs.remove(script.id)
        if scriptDrafts[script.id] == FilledScript(body: script.body, values: fillValues).text {
            scriptDrafts.removeValue(forKey: script.id)
        }
    }

    func resetScriptDraft(_ scriptID: String) {
        editingScriptIDs.remove(scriptID)
        scriptDrafts.removeValue(forKey: scriptID)
    }

    private func syncScriptDrafts(
        from previousValues: [ScriptToken: String],
        to newValues: [ScriptToken: String]
    ) {
        guard !scriptDrafts.isEmpty else { return }
        var updated = scriptDrafts
        var changed = false
        for script in edition.shieldScripts {
            guard let existing = updated[script.id] else { continue }
            let synced = ScriptFill.syncDraft(
                existing,
                template: script.body,
                previousValues: previousValues,
                newValues: newValues
            )
            if synced != existing {
                updated[script.id] = synced
                changed = true
            }
        }
        if changed { scriptDrafts = updated }
    }

    func open(_ reset: ResetItem) {
        stone.load(reset.hapticPattern)
        openReset = reset
    }

    func closeReset() {
        player.stop()
        stone.rewind()
        lastActiveControl = nil
        openReset = nil
    }

    /// Routes VoiceOver's two-finger double tap to whichever control is active or ready.
    func handleMagicTap() {
        if player.isPlaying {
            player.pause()
        } else if stone.stage == .running {
            stone.pause()
        } else if tab == .resets, openReset != nil, sheet == nil {
            if player.isPaused, lastActiveControl == .audio {
                player.resume()
            } else {
                stone.toggleHandsFree()
            }
        } else if player.isPaused {
            player.resume()
        }
    }

    func measureClips() async {
        clipBytes = await fetcher.clipBytes()
    }

    func clearClips() async {
        player.stop()
        await fetcher.clearClips()
        await measureClips()
        if !isKeeping {
            scheduleSave()
            await flushPersonal()
        }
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
        if isDue { await fetchGuide() }
    }

    /// Looks for a newer guide right away, without waiting for the six-hour window.
    func refresh() async {
        await readPersonal()
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await fetchGuide()
    }

    /// The app left the screen. The motor cannot run there, a voice can.
    func leaveScreen() {
        stone.pause(announce: false)
    }

    /// A sheet covers the reset stage, so both the motor and the voice yield.
    private func pauseForSheet() {
        stone.pause(announce: false)
        if let openReset, player.stage(for: openReset) == .fetching {
            player.stop()
        } else if edition.resets.contains(where: { player.stage(for: $0) == .fetching }) {
            player.stop()
        } else {
            player.pause()
        }
    }

    // MARK: Small print

    /// The line that goes with a part of the app.
    func smallPrint(of tab: AppTab) -> SmallPrint {
        if !isKeeping {
            return SmallPrint(words: UIText.notKept, isNews: true, recovery: .openComfort)
        }
        return switch tab {
        case .lifelines: whereItComesFrom
        case .resets: SmallPrint(words: UIText.noScore)
        case .shield: whereItStays
        }
    }

    private var whereItComesFrom: SmallPrint {
        switch (problem, origin) {
        case (.missing, _), (.refused, _):
            SmallPrint(words: AppCopy.verifyFailed, isNews: true, recovery: .retryGuide)
        case (.offline, .downloaded):
            SmallPrint(words: AppCopy.offlineCached, isNews: true, recovery: .retryGuide)
        case (_, .bundled): SmallPrint(words: UIText.bundledGuide)
        case (nil, .downloaded): SmallPrint(words: UIText.editionOf.filling(longDay(edition.editionDate)))
        }
    }

    /// What people type stays on the device, unless there is no room for it.
    private var whereItStays: SmallPrint {
        isKeeping
            ? SmallPrint(words: UIText.staysHere)
            : SmallPrint(words: UIText.notKept, isNews: true, recovery: .openComfort)
    }

    // MARK: The guide

    private var isDue: Bool {
        guard let fetchedAt else { return true }
        return !(0..<Self.freshFor).contains(now().timeIntervalSince(fetchedAt))
    }

    private func fetchGuide() async {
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
        try? watermarkStore.save(guide.watermark)
        edition = guide.edition
        lifelineSearchIndex = edition.lifelines.map(LifelineSearchFields.init)
        origin = .downloaded
        apply(
            .applyEdition(dropIDs: edition.weeklyDrop.map(\.id), retiredIDs: edition.retiredIds),
            editionChanged: true
        )
        let validScriptIDs = Set(edition.shieldScripts.map(\.id))
        if !scriptDrafts.isEmpty {
            let kept = scriptDrafts.filter { validScriptIDs.contains($0.key) }
            if kept.count != scriptDrafts.count { scriptDrafts = kept }
        }
        if !editingScriptIDs.isEmpty {
            let kept = editingScriptIDs.intersection(validScriptIDs)
            if kept != editingScriptIDs { editingScriptIDs = kept }
        }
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
            case .found(let personal):
                self.state.personal = personal
                self.syncSlices(from: self.state, editionChanged: false)
            }
            self.hasReadFiles = true
        }
        readTask = task
        await task.value
    }

    // MARK: Slices

    private func syncSlices(from next: AppState, editionChanged: Bool = false) {
        if tab != next.tab { tab = next.tab }
        if comfort != next.comfort {
            comfort = next.comfort
            if stone.hapticsEnabled != next.comfort.hapticsEnabled {
                stone.hapticsEnabled = next.comfort.hapticsEnabled
            }
        }
        if retiredNotice != next.retiredNotice { retiredNotice = next.retiredNotice }

        let categoryChanged = category != next.category
        if categoryChanged { category = next.category }

        let resetOrderChanged = resetOrder != next.resetOrder
        if resetOrderChanged { resetOrder = next.resetOrder }

        let searchChanged = searchQuery != next.searchQuery
        if searchChanged { searchQuery = next.searchQuery }

        let openOnlyChanged = openOnly != next.openOnly
        if openOnlyChanged { openOnly = next.openOnly }

        let maxApplyTimeChanged = maxApplyTime != next.maxApplyTime
        if maxApplyTimeChanged { maxApplyTime = next.maxApplyTime }

        let savedStatusFilterChanged = savedStatusFilter != next.savedStatusFilter
        if savedStatusFilterChanged { savedStatusFilter = next.savedStatusFilter }

        let includeKidsChanged = includeKids != next.personal.includeKids
        if includeKidsChanged { includeKids = next.personal.includeKids }

        let savedLifelinesChanged = savedLifelines != next.personal.savedLifelines
        if savedLifelinesChanged {
            savedLifelines = next.personal.savedLifelines
            let nextSavedIDs = Set(next.personal.savedLifelines)
            if savedLifelineIDs != nextSavedIDs { savedLifelineIDs = nextSavedIDs }
        }

        let lifelineProgressChanged = lifelineProgress != next.personal.lifelineProgress
        if lifelineProgressChanged {
            lifelineProgress = next.personal.lifelineProgress
        }

        if lifelineNotes != next.personal.lifelineNotes {
            lifelineNotes = next.personal.lifelineNotes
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
        if removedLifeline != next.removedLifeline { removedLifeline = next.removedLifeline }
        if fillValues != next.personal.fillValues { fillValues = next.personal.fillValues }

        let filterChanged =
            includeKidsChanged || searchChanged || openOnlyChanged || maxApplyTimeChanged || editionChanged

        if includeKidsChanged || editionChanged {
            let nextCategories = next.categories
            if categories != nextCategories { categories = nextCategories }
            let nextOpenCount = next.openLifelineCount(in: edition)
            if openLifelineCount != nextOpenCount { openLifelineCount = nextOpenCount }
            let nextScopedCount = next.scopedLifelineCount(in: edition)
            if scopedLifelineCount != nextScopedCount { scopedLifelineCount = nextScopedCount }
        }
        if filterChanged || categoryChanged {
            let nextActiveFilters = next.activeFilterCount
            if activeFilterCount != nextActiveFilters { activeFilterCount = nextActiveFilters }
            let results = next.fieldGuideResults(in: edition, searchIndex: lifelineSearchIndex)
            if filterChanged, categoryCounts != results.categoryCounts {
                categoryCounts = results.categoryCounts
            }
            if visibleLifelines != results.visibleLifelines {
                visibleLifelines = results.visibleLifelines
            }
        }
        if savedLifelinesChanged || editionChanged {
            let nextSavedLifelineItems = next.savedLifelines(in: edition)
            if savedLifelineItems != nextSavedLifelineItems { savedLifelineItems = nextSavedLifelineItems }
        }
        if savedLifelinesChanged || lifelineProgressChanged || editionChanged {
            var nextSavedCounts: [LifelineProgress?: Int] = [
                nil: next.savedLifelineCount(for: nil, in: edition),
            ]
            for progress in LifelineProgress.allCases {
                nextSavedCounts[progress] = next.savedLifelineCount(for: progress, in: edition)
            }
            if savedStatusCounts != nextSavedCounts { savedStatusCounts = nextSavedCounts }
        }
        if savedLifelinesChanged || lifelineProgressChanged || savedStatusFilterChanged || editionChanged {
            let nextFilteredSaved = next.filteredSavedLifelines(in: edition)
            if filteredSavedLifelineItems != nextFilteredSaved {
                filteredSavedLifelineItems = nextFilteredSaved
            }
        }
        if favoriteResetsChanged || resetOrderChanged || editionChanged {
            let nextOrderedResets = next.resets(in: edition)
            if orderedResets != nextOrderedResets { orderedResets = nextOrderedResets }
        }
        if readDropsChanged || editionChanged {
            let nextCaughtUp = next.isCaughtUp(with: edition)
            if isCaughtUp != nextCaughtUp { isCaughtUp = nextCaughtUp }
        }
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
