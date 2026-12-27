import Foundation

/// Something the reader did, or a new edition arriving.
enum AppEvent: Equatable, Sendable {
    case selectTab(AppTab)
    case selectCategory(LifelineCategory?)
    case setSearchQuery(String)
    case setOpenOnly(Bool)
    case setMaxApplyTime(ApplyTimeFilter)
    case clearFieldGuideFilters
    case selectResetOrder(ResetOrder)
    case setIncludeKids(Bool)
    case toggleSavedLifeline(String)
    case undoUnsaveLifeline
    case dismissRemovedLifeline
    case setLifelineProgress(String, LifelineProgress)
    case setLifelineNote(String, String)
    case selectSavedStatusFilter(LifelineProgress?)
    case toggleFavoriteReset(String)
    case toggleDropRead(String)
    case editUrgent(slot: Int, text: String)
    case toggleUrgent(slot: Int)
    case editDelegate(String)
    case toggleDelegate
    case editLeaveUndone(String)
    case resetForTomorrow
    case undoReset
    case setFillValue(ScriptToken, String)
    case clearFillValues
    case setPalette(PaletteID?)
    case setScale(Int)
    case setThumbSide(ThumbSide)
    case setHapticsEnabled(Bool)
    case applyEdition(dropIDs: [String], retiredIDs: [String])
    case dismissRetiredNotice
}

extension AppState {
    /// Every change the app can make to its own state.
    ///
    /// `state_machine_vectors.json` holds this and the Dart reducer to one set
    /// of answers.
    mutating func apply(_ event: AppEvent) {
        switch event {
        case .selectTab(let tab):
            self.tab = tab
        case .selectCategory(let category):
            if category != .kidsAtHome || personal.includeKids { self.category = category }
        case .setSearchQuery(let query):
            searchQuery = ScriptFill.clip(query)
        case .setOpenOnly(let openOnly):
            self.openOnly = openOnly
        case .setMaxApplyTime(let maxApplyTime):
            self.maxApplyTime = maxApplyTime
        case .clearFieldGuideFilters:
            category = nil
            searchQuery = ""
            openOnly = false
            maxApplyTime = .any
        case .selectResetOrder(let order):
            resetOrder = order
        case .setIncludeKids(let include):
            personal.includeKids = include
            if !include, category == .kidsAtHome { category = nil }
        case .toggleSavedLifeline(let id):
            if let index = personal.savedLifelines.firstIndex(of: id) {
                let priorProgress = personal.lifelineProgress.removeValue(forKey: id) ?? .toCheck
                let priorNote = personal.lifelineNotes.removeValue(forKey: id)
                personal.savedLifelines.remove(at: index)
                removedLifeline = RemovedLifeline(id: id, progress: priorProgress, index: index, note: priorNote)
            } else {
                personal.savedLifelines.append(id)
                personal.lifelineProgress[id] = .toCheck
                if removedLifeline?.id == id { removedLifeline = nil }
            }
        case .undoUnsaveLifeline:
            guard let removed = removedLifeline else { return }
            if !personal.savedLifelines.contains(removed.id) {
                let insertAt = min(max(removed.index, 0), personal.savedLifelines.count)
                personal.savedLifelines.insert(removed.id, at: insertAt)
            }
            personal.lifelineProgress[removed.id] = removed.progress
            if let note = removed.note, !note.allSatisfy(\.isWhitespace) {
                personal.lifelineNotes[removed.id] = note
            }
            removedLifeline = nil
        case .dismissRemovedLifeline:
            removedLifeline = nil
        case .setLifelineProgress(let id, let progress):
            if personal.savedLifelines.contains(id) {
                personal.lifelineProgress[id] = progress
            }
        case .setLifelineNote(let id, let text):
            guard personal.savedLifelines.contains(id) else { return }
            let line = ScriptFill.clip(text)
            if line.allSatisfy(\.isWhitespace) {
                personal.lifelineNotes.removeValue(forKey: id)
            } else {
                personal.lifelineNotes[id] = line
            }
        case .selectSavedStatusFilter(let progress):
            savedStatusFilter = progress
        case .toggleFavoriteReset(let id):
            personal.favoriteResets.toggle(id)
        case .toggleDropRead(let id):
            personal.readDrops.toggle(id)
        case .editUrgent(let slot, let text):
            guard let line = Self.urgentLine(slot) else { return }
            editCard { $0[keyPath: line].edit(text) }
        case .toggleUrgent(let slot):
            guard let line = Self.urgentLine(slot) else { return }
            personal.triage[keyPath: line].setDone(!personal.triage[keyPath: line].done)
        case .editDelegate(let text):
            editCard { $0.delegate.edit(text) }
        case .toggleDelegate:
            personal.triage.delegate.setDone(!personal.triage.delegate.done)
        case .editLeaveUndone(let text):
            editCard { $0.leaveUndone = ScriptFill.clip(text) }
        case .resetForTomorrow:
            guard !personal.triage.isBlank else { return }
            clearedTriage = personal.triage
            personal.triage = TriageCard()
        case .undoReset:
            guard let card = clearedTriage else { return }
            personal.triage = card
            clearedTriage = nil
        case .setFillValue(let token, let text):
            let line = ScriptFill.clip(text)
            personal.fillValues[token] = line.isEmpty ? nil : line
        case .clearFillValues:
            personal.fillValues.removeAll()
        case .setPalette(let palette):
            comfort.palette = palette
        case .setScale(let scale):
            if WireLimits.comfortScales.contains(scale) { comfort.scaleMilli = scale }
        case .setThumbSide(let side):
            comfort.thumbSide = side
        case .setHapticsEnabled(let enabled):
            comfort.hapticsEnabled = enabled
        case .applyEdition(let dropIDs, let retiredIDs):
            let before = personal.savedLifelines.count + personal.favoriteResets.count
            personal.savedLifelines.removeAll(where: retiredIDs.contains)
            for id in retiredIDs {
                personal.lifelineProgress.removeValue(forKey: id)
                personal.lifelineNotes.removeValue(forKey: id)
            }
            if let removed = removedLifeline, retiredIDs.contains(removed.id) {
                removedLifeline = nil
            }
            personal.favoriteResets.removeAll(where: retiredIDs.contains)
            personal.readDrops.removeAll { !dropIDs.contains($0) }
            retiredNotice += before
                - personal.savedLifelines.count
                - personal.favoriteResets.count
        case .dismissRetiredNotice:
            retiredNotice = 0
        }
    }

    /// Text fields follow the card and then report what they show, so an edit
    /// may change nothing. Only a real one drops the undo copy.
    private mutating func editCard(_ edit: (inout TriageCard) -> Void) {
        let before = personal.triage
        edit(&personal.triage)
        if personal.triage != before { clearedTriage = nil }
    }

    private static func urgentLine(_ slot: Int) -> WritableKeyPath<TriageCard, TriageItem>? {
        switch slot {
        case 0: \.first
        case 1: \.second
        default: nil
        }
    }
}

/// Pre-lowercased searchable text fields for one `Lifeline`.
///
/// Each field stays separate so queries cannot match across field boundaries.
struct LifelineSearchFields: Equatable, Sendable {
    let name: String
    let tagline: String
    let whatItActuallyIs: String
    let whoReallyQualifies: String
    let theCatch: String

    init(_ lifeline: Lifeline) {
        name = lifeline.name.lowercased()
        tagline = lifeline.tagline.lowercased()
        whatItActuallyIs = lifeline.whatItActuallyIs.lowercased()
        whoReallyQualifies = lifeline.whoReallyQualifies.lowercased()
        theCatch = lifeline.theCatch.lowercased()
    }

    func matches(needle: String) -> Bool {
        name.contains(needle)
            || tagline.contains(needle)
            || whatItActuallyIs.contains(needle)
            || whoReallyQualifies.contains(needle)
            || theCatch.contains(needle)
    }
}

/// Counts and visible lifelines computed in a single pass over an edition.
struct FieldGuideResults: Equatable, Sendable {
    let categoryCounts: [LifelineCategory?: Int]
    let visibleLifelines: [Lifeline]
}

// MARK: - What the state shows from an edition

extension AppState {
    /// Categories offered as filters.
    var categories: [LifelineCategory] {
        LifelineCategory.allCases.filter { $0 != .kidsAtHome || personal.includeKids }
    }

    /// Computes all category counts and visible lifelines (paused ones last)
    /// in a single pass over `edition.lifelines`.
    func fieldGuideResults(
        in edition: Edition,
        searchIndex: [LifelineSearchFields]? = nil
    ) -> FieldGuideResults {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let maxMinutes = maxApplyTime.maxMinutes
        let validIndex = searchIndex?.count == edition.lifelines.count ? searchIndex : nil

        var counts: [LifelineCategory?: Int] = [nil: 0]
        counts.reserveCapacity(LifelineCategory.allCases.count + 1)
        for cat in LifelineCategory.allCases {
            counts[cat] = 0
        }

        var active: [Lifeline] = []
        var paused: [Lifeline] = []

        for (index, lifeline) in edition.lifelines.enumerated() {
            if lifeline.kidsOnly && !personal.includeKids { continue }
            if openOnly && lifeline.liveStatus != .open { continue }
            if let maxMinutes, lifeline.applyMinutes > maxMinutes { continue }

            if !needle.isEmpty {
                let matched: Bool
                if let validIndex {
                    matched = validIndex[index].matches(needle: needle)
                } else {
                    matched = Self.matchesQuery(lifeline, needle: needle)
                }
                if !matched { continue }
            }

            counts[nil, default: 0] += 1
            counts[lifeline.category, default: 0] += 1

            if category == nil || lifeline.category == category {
                if lifeline.liveStatus == .paused {
                    paused.append(lifeline)
                } else {
                    active.append(lifeline)
                }
            }
        }

        return FieldGuideResults(
            categoryCounts: counts,
            visibleLifelines: active + paused
        )
    }

    /// Programs that match the filters, paused ones last.
    func lifelines(in edition: Edition) -> [Lifeline] {
        let shown = lifelinesMatchingBaseFilters(in: edition).filter {
            category == nil || $0.category == category
        }
        return shown.filter { $0.liveStatus != .paused } + shown.filter { $0.liveStatus == .paused }
    }

    /// Number of programs matching active search, status, apply-time, and kids
    /// filters for `category`, or across all visible categories when nil.
    func lifelineCount(for category: LifelineCategory?, in edition: Edition) -> Int {
        let matching = lifelinesMatchingBaseFilters(in: edition)
        guard let category else { return matching.count }
        return matching.filter { $0.category == category }.count
    }

    /// Number of programs in scope (respecting kids visibility) with confirmed
    /// open status.
    func openLifelineCount(in edition: Edition) -> Int {
        edition.lifelines.filter { lifeline in
            (!lifeline.kidsOnly || personal.includeKids) && lifeline.liveStatus == .open
        }.count
    }

    /// Total number of programs in scope (respecting kids visibility) before
    /// transient Field Guide filters.
    func scopedLifelineCount(in edition: Edition) -> Int {
        edition.lifelines.filter { lifeline in
            !lifeline.kidsOnly || personal.includeKids
        }.count
    }

    /// Number of non-default transient Field Guide filters currently active.
    var activeFilterCount: Int {
        (!searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 1 : 0)
            + (openOnly ? 1 : 0)
            + (maxApplyTime != .any ? 1 : 0)
            + (category != nil ? 1 : 0)
    }

    private func lifelinesMatchingBaseFilters(in edition: Edition) -> [Lifeline] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let maxMinutes = maxApplyTime.maxMinutes
        return edition.lifelines.filter { lifeline in
            (!lifeline.kidsOnly || personal.includeKids)
                && (!openOnly || lifeline.liveStatus == .open)
                && (maxMinutes.map { lifeline.applyMinutes <= $0 } ?? true)
                && (needle.isEmpty || Self.matchesQuery(lifeline, needle: needle))
        }
    }

    private static func matchesQuery(_ lifeline: Lifeline, needle: String) -> Bool {
        lifeline.name.lowercased().contains(needle)
            || lifeline.tagline.lowercased().contains(needle)
            || lifeline.whatItActuallyIs.lowercased().contains(needle)
            || lifeline.whoReallyQualifies.lowercased().contains(needle)
            || lifeline.theCatch.lowercased().contains(needle)
    }

    /// Saved programs still in the edition, oldest first.
    func savedLifelines(in edition: Edition) -> [Lifeline] {
        personal.savedLifelines.compactMap { id in edition.lifelines.first { $0.id == id } }
    }

    /// Saved programs still in the edition matching `savedStatusFilter`, oldest first.
    func filteredSavedLifelines(in edition: Edition) -> [Lifeline] {
        let saved = savedLifelines(in: edition)
        guard let filter = savedStatusFilter else { return saved }
        return saved.filter { (personal.lifelineProgress[$0.id] ?? .toCheck) == filter }
    }

    /// Number of saved programs in `edition` with `progress`, or all saved
    /// programs when nil.
    func savedLifelineCount(for progress: LifelineProgress?, in edition: Edition) -> Int {
        let saved = savedLifelines(in: edition)
        guard let progress else { return saved.count }
        return saved.filter { (personal.lifelineProgress[$0.id] ?? .toCheck) == progress }.count
    }

    /// Resets with favorites first, ordered or filtered by duration.
    func resets(in edition: Edition) -> [ResetItem] {
        let favorites = Set(personal.favoriteResets)
        let pinned = edition.resets.filter { favorites.contains($0.id) }
        let rest = edition.resets.filter { !favorites.contains($0.id) }
        switch resetOrder {
        case .all:
            return pinned + rest
        case .shortestFirst:
            return pinned + sortedByDuration(rest)
        case .twoMinutesOrLess:
            let quickPinned = pinned.filter { $0.durationSeconds <= 120 }
            let quickRest = sortedByDuration(rest.filter { $0.durationSeconds <= 120 })
            let quick = quickPinned + quickRest
            return quick.isEmpty ? pinned + sortedByDuration(rest) : quick
        }
    }

    /// True when no Weekly Drop card is left to read.
    func isCaughtUp(with edition: Edition) -> Bool {
        edition.weeklyDrop.allSatisfy { personal.readDrops.contains($0.id) }
    }

    private func sortedByDuration(_ items: [ResetItem]) -> [ResetItem] {
        items.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.durationSeconds != rhs.element.durationSeconds {
                    return lhs.element.durationSeconds < rhs.element.durationSeconds
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}

private extension [String] {
    /// Takes an id out, or adds it at the end.
    mutating func toggle(_ id: String) {
        if let index = firstIndex(of: id) { remove(at: index) } else { append(id) }
    }
}
