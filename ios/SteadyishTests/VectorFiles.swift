import Foundation
import Testing

/// A JSON value the tests can look into and change.
enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

/// One entry of a shared vector file, shown by name in the test report.
struct VectorCase: Sendable, CustomTestStringConvertible {
    let json: JSONValue
    let testDescription: String

    subscript(key: String) -> JSONValue { json[key] }
}

/// The files in `test_vectors/`, which the Dart tests read too.
///
/// Simulators can read the Mac's own files, so nothing is copied into the
/// test bundle and nothing can go stale.
enum VectorFile: String {
    case audio = "audio_sha256_vectors"
    case design = "design_wcag_vectors"
    case ed25519 = "ed25519_rfc8032"
    case haptics = "haptic_pattern_vectors"
    case invalidEditions = "edition_invalid_cases"
    case scripts = "script_interpolation_vectors"
    case state = "state_machine_vectors"
    case validEdition = "edition_valid_triad"

    func load() throws -> JSONValue {
        let folder = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "test_vectors")
        let data = try Data(contentsOf: folder.appending(path: "\(rawValue).json"))
        return try JSONDecoder().decode(JSONValue.self, from: data)
    }

    /// Every entry under `key`. An empty list fails, so no test can pass by
    /// checking nothing.
    func cases(_ key: String) throws -> [VectorCase] {
        let entries = try load()[key].list
        guard !entries.isEmpty else { throw VectorError("no entries under \(key)") }
        return entries.enumerated().map { index, json in
            VectorCase(json: json, testDescription: (try? json["name"].text) ?? "\(key) \(index)")
        }
    }
}

struct VectorError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) { self.description = description }
}

extension JSONValue {
    subscript(key: String) -> JSONValue {
        if case .object(let members) = self { members[key] ?? .null } else { .null }
    }

    var isNull: Bool { self == .null }

    var text: String {
        get throws {
            guard case .string(let value) = self else { throw VectorError("not text: \(self)") }
            return value
        }
    }

    var whole: Int {
        get throws {
            guard case .int(let value) = self else { throw VectorError("not whole: \(self)") }
            return value
        }
    }

    var flag: Bool {
        get throws {
            guard case .bool(let value) = self else { throw VectorError("not a flag: \(self)") }
            return value
        }
    }

    var list: [JSONValue] {
        get throws {
            guard case .array(let value) = self else { throw VectorError("not a list: \(self)") }
            return value
        }
    }

    var bytes: Data {
        get throws {
            guard let data = try Data(base64Encoded: text) else { throw VectorError("not base64") }
            return data
        }
    }

    var data: Data {
        get throws { try JSONEncoder().encode(self) }
    }

    /// Reads a value of any decodable type.
    func decoded<Value: Decodable>(as type: Value.Type = Value.self) throws -> Value {
        try JSONDecoder().decode(type, from: data)
    }

    /// Reads a frozen name.
    func named<Name: RawRepresentable>(_ type: Name.Type = Name.self) throws -> Name
    where Name.RawValue == String {
        guard let value = try Name(rawValue: text) else { throw VectorError("unknown: \(self)") }
        return value
    }

    init(encoding value: some Encodable) throws {
        self = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
    }

    /// The same value without null members, which Swift leaves out.
    var withoutNulls: JSONValue {
        switch self {
        case .array(let values): .array(values.map(\.withoutNulls))
        case .object(let members): .object(members.filter { !$1.isNull }.mapValues(\.withoutNulls))
        default: self
        }
    }

    /// Returns a copy with the value at `path` replaced, or taken out if nil.
    func setting(
        _ path: ArraySlice<JSONValue>, to value: JSONValue?, isNew: Bool = false
    ) throws -> JSONValue {
        guard let step = path.first else { return value ?? .null }
        let rest = path.dropFirst()
        switch (self, step) {
        case (.object(var members), .string(let key)):
            let old = members[key]
            guard (old == nil) == (isNew && rest.isEmpty) else {
                throw VectorError("\(isNew ? "already a" : "no") member \(key)")
            }
            members[key] = rest.isEmpty ? value : try old?.setting(rest, to: value, isNew: isNew)
            return .object(members)
        case (.array(var values), .int(let index)):
            values[index] = try values[index].setting(rest, to: value, isNew: isNew)
            return .array(values)
        default:
            throw VectorError("no such path: \(step)")
        }
    }
}

extension JSONValue: Codable {
    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let value = try? c.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? c.decode(Int.self) {
            self = .int(value)
        } else if let value = try? c.decode(Double.self) {
            self = .double(value)
        } else if let value = try? c.decode(String.self) {
            self = .string(value)
        } else if let value = try? c.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try c.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let value): try c.encode(value)
        case .int(let value): try c.encode(value)
        case .double(let value): try c.encode(value)
        case .string(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        }
    }
}
