import Foundation

/// Something in an edition that breaks the wire format.
struct WireError: Error, Equatable {
    let message: String
}

/// Strict readers for wire fields. Each one throws instead of guessing, and
/// each matches `JsonReader` in `steadyish_core`.
extension KeyedDecodingContainer {
    func text(_ key: Key, max: Int) throws -> String {
        let value = try decode(String.self, forKey: key)
        guard !value.allSatisfy(\.isWhitespace), value.utf16.count <= max else {
            throw broken(key, "blank or longer than \(max)")
        }
        return value
    }

    func optionalText(_ key: Key, max: Int) throws -> String? {
        guard try contains(key) && !decodeNil(forKey: key) else { return nil }
        return try text(key, max: max)
    }

    func optionalFlag(_ key: Key) throws -> Bool? {
        guard try contains(key) && !decodeNil(forKey: key) else { return nil }
        return try decode(Bool.self, forKey: key)
    }

    func constant(_ key: Key, _ expected: String) throws -> String {
        let value = try decode(String.self, forKey: key)
        guard value == expected else { throw broken(key, "expected \(expected)") }
        return value
    }

    func whole(_ key: Key, _ range: ClosedRange<Int>) throws -> Int {
        let value = try decode(Int.self, forKey: key)
        guard range.contains(value) else { throw broken(key, "outside \(range)") }
        return value
    }

    func slug(_ key: Key) throws -> String {
        let value = try text(key, max: 80)
        guard WireRules.isJoined(value, by: "-") else { throw broken(key, "not a slug") }
        return value
    }

    func situation(_ key: Key) throws -> String {
        let value = try text(key, max: 80)
        guard WireRules.isJoined(value, by: "_") else { throw broken(key, "not a situation") }
        return value
    }

    func sha256(_ key: Key) throws -> String {
        let value = try text(key, max: 64)
        guard WireRules.isDigest(value) else { throw broken(key, "not a SHA-256 digest") }
        return value
    }

    func phone(_ key: Key) throws -> String {
        let value = try text(key, max: 20)
        let digits = value.utf8.allSatisfy { WireRules.isDigit($0) || $0 == UInt8(ascii: "-") }
        guard digits, value.count > 1, value.first != "-", value.last != "-" else {
            throw broken(key, "not a phone number")
        }
        return value
    }

    func link(_ key: Key) throws -> String {
        let value = try text(key, max: 2048)
        guard WireRules.isPlainLink(value) else { throw broken(key, "not a plain https link") }
        return value
    }

    func optionalLink(_ key: Key) throws -> String? {
        guard try contains(key) && !decodeNil(forKey: key) else { return nil }
        return try link(key)
    }

    func day(_ key: Key) throws -> String {
        let value = try text(key, max: 10)
        guard WireRules.isDay(value) else { throw broken(key, "not a calendar day") }
        return value
    }

    func instant(_ key: Key) throws -> String {
        let value = try text(key, max: 20)
        guard WireRules.date(fromInstant: value) != nil else {
            throw broken(key, "not a UTC time")
        }
        return value
    }

    func list<Element: Decodable>(
        _ key: Key,
        of type: Element.Type,
        _ range: ClosedRange<Int>
    ) throws -> [Element] {
        let values = try decode([Element].self, forKey: key)
        guard range.contains(values.count) else { throw broken(key, "wrong number of entries") }
        return values
    }

    func texts(_ key: Key, _ range: ClosedRange<Int>) throws -> [String] {
        let values = try list(key, of: String.self, range)
        guard values.allSatisfy({ !$0.allSatisfy(\.isWhitespace) }) else {
            throw broken(key, "holds a blank entry")
        }
        return values
    }

    private func broken(_ key: Key, _ message: String) -> DecodingError {
        .dataCorruptedError(forKey: key, in: self, debugDescription: message)
    }
}

/// Small checks on strings, with no regular expressions to disagree about.
enum WireRules {
    static func isDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }

    /// Lower-case letters and digits in groups joined by `separator`.
    static func isJoined(_ value: String, by separator: Character) -> Bool {
        value.split(separator: separator, omittingEmptySubsequences: false).allSatisfy { part in
            !part.isEmpty && part.utf8.allSatisfy {
                isDigit($0) || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0)
            }
        }
    }

    static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            isDigit($0) || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains($0)
        }
    }

    static func isPlainLink(_ value: String) -> Bool {
        guard !value.contains(where: \.isWhitespace),
              let parts = URLComponents(string: value),
              parts.scheme == "https",
              let host = parts.host, host.contains("."),
              parts.user == nil, parts.password == nil,
              parts.port == nil || parts.port == 443
        else { return false }
        return URL(string: value) != nil
    }

    static func isDay(_ value: String) -> Bool {
        let bytes = Array(value.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-"),
              let year = number(bytes[0..<4]),
              let month = number(bytes[5..<7]), (1...12).contains(month),
              let day = number(bytes[8..<10]), day >= 1
        else { return false }
        let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
        let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return day <= lengths[month - 1]
    }

    /// Reads `YYYY-MM-DDTHH:MM:SSZ` and nothing else.
    static func date(fromInstant value: String) -> Date? {
        let bytes = Array(value.utf8)
        guard bytes.count == 20,
              isDay(String(value.prefix(10))),
              bytes[10] == UInt8(ascii: "T"), bytes[13] == UInt8(ascii: ":"),
              bytes[16] == UInt8(ascii: ":"), bytes[19] == UInt8(ascii: "Z"),
              let hour = number(bytes[11..<13]), hour < 24,
              let minute = number(bytes[14..<16]), minute < 60,
              let second = number(bytes[17..<19]), second < 60
        else { return nil }
        return try? Date(value, strategy: .iso8601)
    }

    private static func number(_ bytes: ArraySlice<UInt8>) -> Int? {
        bytes.reduce(0 as Int?) { total, byte in
            guard let total, isDigit(byte) else { return nil }
            return total * 10 + Int(byte - UInt8(ascii: "0"))
        }
    }
}

extension HapticPattern {
    /// Wire names of every field outside the safe range.
    var problems: [String] {
        let segment = HapticLimits.minSegmentMs...HapticLimits.maxSegmentMs
        var out: [String] = []
        func check(_ key: CodingKeys, _ value: Int, _ range: ClosedRange<Int>) {
            if !range.contains(value) { out.append(key.rawValue) }
        }
        check(.cycles, cycles, HapticLimits.minCycles...HapticLimits.maxCycles)
        check(.inhaleMs, inhaleMs, segment)
        if topUpInhaleMs != 0 { check(.topUpInhaleMs, topUpInhaleMs, segment) }
        check(.exhaleMs, exhaleMs, segment)
        check(.pauseMs, pauseMs, segment)
        check(
            .intensityMilli,
            intensityMilli,
            HapticLimits.minIntensityMilli...HapticLimits.maxIntensityMilli
        )
        return out
    }

    func validate() throws {
        if let first = problems.first { throw WireError(message: "\(first) is out of range") }
    }
}

extension AudioAsset {
    /// The only address a clip with this name and digest may have.
    static func address(clipID: String, sha256: String) -> String {
        "\(WireLimits.audioURLPrefix)\(clipID).\(sha256.prefix(12)).m4a"
    }
}

extension ResetItem {
    /// The transcript in pieces that VoiceOver can step through.
    var paragraphs: [String] { transcript.components(separatedBy: "\n\n") }

    func validate() throws {
        guard let audio else { return }
        guard audio.url == AudioAsset.address(clipID: id, sha256: audio.sha256) else {
            throw WireError(message: "a clip must be named after its own digest")
        }
    }
}

extension Edition {
    func validate() throws {
        let sections = [
            weeklyDrop.map(\.id), lifelines.map(\.id), resets.map(\.id),
            shieldScripts.map(\.id), stillUsPrompts.map(\.id),
        ]
        for ids in sections where Set(ids).count != ids.count {
            throw WireError(message: "an id appears twice")
        }
        guard Set(sections.joined()).isDisjoint(with: retiredIds) else {
            throw WireError(message: "an id is both live and retired")
        }
        guard crisisHelplines.contains(where: { $0.phoneOrSms == WireLimits.crisisNumber }) else {
            throw WireError(message: "988 must always be listed")
        }
    }
}
