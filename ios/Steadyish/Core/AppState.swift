import Foundation

/// How the app looks and feels. Nothing in here is personal.
struct ComfortSettings: Equatable, Sendable {
    /// Chosen palette, or nil to match the device.
    var palette: PaletteID?
    /// Extra text scale on top of the system setting, in thousandths.
    var scaleMilli = 1000
    var thumbSide = ThumbSide.right
    /// Whether Pocket Stone resets vibrate on devices with a haptic motor.
    var hapticsEnabled = true

    /// Picks the palette to draw. If the device asks for more contrast, a
    /// chosen palette gets its high-contrast twin.
    func resolvedPalette(systemDark: Bool, systemHighContrast: Bool) -> PaletteID {
        let dark = palette?.isDark ?? systemDark
        let strong = (palette?.isHighContrast ?? false) || systemHighContrast
        return switch (dark, strong) {
        case (false, false): .daylight
        case (true, false): .evening
        case (false, true): .daylightHighContrast
        case (true, true): .eveningHighContrast
        }
    }
}

/// One line on today's card. A blank line is never done.
struct TriageItem: Equatable, Sendable {
    private(set) var text = ""
    private(set) var done = false

    var isBlank: Bool { text.isBlank }

    mutating func edit(_ value: String) {
        text = ScriptFill.clip(value)
        done = done && !isBlank
    }

    mutating func setDone(_ value: Bool) {
        done = value && !isBlank
    }
}

/// Two urgent things, one to hand off, and one to let go. There is no third.
struct TriageCard: Equatable, Sendable {
    var first = TriageItem()
    var second = TriageItem()
    var delegate = TriageItem()
    var leaveUndone = ""

    var isBlank: Bool {
        first.isBlank && second.isBlank && delegate.isBlank && leaveUndone.isBlank
    }
}

/// Everything the reader saved or typed. It stays on the device.
struct PersonalState: Equatable, Sendable {
    var includeKids = false
    /// Saved programs, oldest first.
    var savedLifelines: [String] = []
    /// Local progress for each saved program.
    var lifelineProgress: [String: LifelineProgress] = [:]
    /// Private single-line note for each saved program.
    var lifelineNotes: [String: String] = [:]
    /// Resets kept at the top, oldest first.
    var favoriteResets: [String] = []
    var readDrops: [String] = []
    var triage = TriageCard()
    var fillValues: [ScriptToken: String] = [:]

    static func == (lhs: PersonalState, rhs: PersonalState) -> Bool {
        lhs.includeKids == rhs.includeKids
            && lhs.savedLifelines == rhs.savedLifelines
            && lhs.savedLifelines.allSatisfy { id in
                (lhs.lifelineProgress[id] ?? .toCheck) == (rhs.lifelineProgress[id] ?? .toCheck)
            }
            && lhs.savedLifelines.allSatisfy { id in
                lhs.lifelineNotes[id] == rhs.lifelineNotes[id]
            }
            && lhs.favoriteResets == rhs.favoriteResets
            && lhs.readDrops == rhs.readDrops
            && lhs.triage == rhs.triage
            && ScriptToken.allCases.allSatisfy { lhs.fillValues[$0] == rhs.fillValues[$0] }
    }
}

/// A recently unsaved program, kept in memory so one tap can bring it back
/// at its previous position with its local progress and note intact.
struct RemovedLifeline: Equatable, Sendable {
    let id: String
    let progress: LifelineProgress
    let index: Int
    var note: String? = nil
}

/// The whole app in one value.
struct AppState: Equatable, Sendable {
    var tab = AppTab.lifelines
    var category: LifelineCategory?
    /// Transient keyword query for the Field Guide. Never persisted.
    var searchQuery = ""
    /// Whether the Field Guide shows only open programs. Never persisted.
    var openOnly = false
    /// Quick apply-time filter for the Field Guide. Never persisted.
    var maxApplyTime = ApplyTimeFilter.any
    /// Transient progress filter for the saved list, or nil for all. Never persisted.
    var savedStatusFilter: LifelineProgress?
    var resetOrder = ResetOrder.all
    var personal = PersonalState()
    var comfort = ComfortSettings()
    /// Yesterday's card, kept in memory so one tap can bring it back.
    var clearedTriage: TriageCard?
    /// Most recently unsaved program, kept in memory so one tap can bring it back.
    var removedLifeline: RemovedLifeline?
    /// Saved things that were retired and not yet mentioned.
    var retiredNotice = 0
}

// MARK: - Storage

// Restoring never fails. One damaged field falls back to its default and
// leaves the rest alone, because losing a saved list would hurt more than
// losing one line of it.

extension ComfortSettings: Codable {
    enum CodingKeys: String, CodingKey {
        case palette
        case scaleMilli = "scale_milli"
        case thumbSide = "thumb_side"
        case hapticsEnabled = "haptics_enabled"
    }

    init(from decoder: any Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        palette = c.readable(.palette)
        thumbSide = c.readable(.thumbSide) ?? .right
        if let scale: Int = c.readable(.scaleMilli), WireLimits.comfortScales.contains(scale) {
            scaleMilli = scale
        }
        hapticsEnabled = c.readable(.hapticsEnabled) ?? true
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(palette, forKey: .palette)
        try c.encode(scaleMilli, forKey: .scaleMilli)
        try c.encode(thumbSide, forKey: .thumbSide)
        try c.encode(hapticsEnabled, forKey: .hapticsEnabled)
    }
}

extension TriageItem: Codable {
    enum CodingKeys: String, CodingKey {
        case text, done
    }

    init(from decoder: any Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        edit(c.readable(.text) ?? "")
        setDone(c.readable(.done) ?? false)
    }
}

extension TriageCard: Codable {
    enum CodingKeys: String, CodingKey {
        case urgent, delegate
        case leaveUndone = "leave_undone"
    }

    init(from decoder: any Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        let urgent: [TriageItem] = c.readable(.urgent) ?? []
        first = urgent.first ?? TriageItem()
        second = urgent.dropFirst().first ?? TriageItem()
        delegate = c.readable(.delegate) ?? TriageItem()
        leaveUndone = ScriptFill.clip(c.readable(.leaveUndone) ?? "")
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode([first, second], forKey: .urgent)
        try c.encode(delegate, forKey: .delegate)
        try c.encode(leaveUndone, forKey: .leaveUndone)
    }
}

extension PersonalState: Codable {
    enum CodingKeys: String, CodingKey {
        case includeKids = "include_kids"
        case savedLifelines = "saved_lifelines"
        case lifelineProgress = "lifeline_progress"
        case lifelineNotes = "lifeline_notes"
        case favoriteResets = "favorite_resets"
        case readDrops = "read_drops"
        case triage
        case fillValues = "fill_values"
    }

    init(from decoder: any Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        includeKids = c.readable(.includeKids) ?? false
        savedLifelines = c.readableIDs(.savedLifelines)
        let rawProgress: [String: Readable<String>] = c.readable(.lifelineProgress) ?? [:]
        for id in savedLifelines {
            lifelineProgress[id] = rawProgress[id]?.value.flatMap(LifelineProgress.init(rawValue:)) ?? .toCheck
        }
        let rawNotes: [String: Readable<String>] = c.readable(.lifelineNotes) ?? [:]
        for id in savedLifelines {
            let line = ScriptFill.clip(rawNotes[id]?.value ?? "")
            if !line.isBlank { lifelineNotes[id] = line }
        }
        favoriteResets = c.readableIDs(.favoriteResets)
        readDrops = c.readableIDs(.readDrops)
        triage = c.readable(.triage) ?? TriageCard()
        let fills: [String: Readable<String>] = c.readable(.fillValues) ?? [:]
        for token in ScriptToken.allCases {
            let line = ScriptFill.clip(fills[token.rawValue]?.value ?? "")
            if !line.isBlank { fillValues[token] = line }
        }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(includeKids, forKey: .includeKids)
        try c.encode(savedLifelines, forKey: .savedLifelines)
        let progress = savedLifelines.map { ($0, (lifelineProgress[$0] ?? .toCheck).rawValue) }
        try c.encode(Dictionary(progress, uniquingKeysWith: { first, _ in first }), forKey: .lifelineProgress)
        let notes: [(String, String)] = savedLifelines.compactMap { id in
            guard let note = lifelineNotes[id], !note.isBlank else { return nil }
            return (id, note)
        }
        try c.encode(Dictionary(notes, uniquingKeysWith: { first, _ in first }), forKey: .lifelineNotes)
        try c.encode(favoriteResets, forKey: .favoriteResets)
        try c.encode(readDrops, forKey: .readDrops)
        try c.encode(triage, forKey: .triage)
        let fills = fillValues.map { ($0.key.rawValue, $0.value) }
        try c.encode(Dictionary(uniqueKeysWithValues: fills), forKey: .fillValues)
    }
}

/// Holds nil where a value cannot be read, so its neighbors survive.
private struct Readable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) {
        value = try? Value(from: decoder)
    }
}

private extension KeyedDecodingContainer {
    func readable<Value: Decodable>(_ key: Key) -> Value? {
        (try? decodeIfPresent(Value.self, forKey: key)) ?? nil
    }

    func readableIDs(_ key: Key) -> [String] {
        let stored: [Readable<String>] = readable(key) ?? []
        var ids: [String] = []
        for id in stored.compactMap(\.value)
        where id.utf8.count <= 80 && WireRules.isJoined(id, by: "-") && !ids.contains(id) {
            ids.append(id)
        }
        return ids
    }
}

private extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
