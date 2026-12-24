import CryptoKit
import Foundation

extension EditionFailure: Error {}

/// The last edition shown, so an older one cannot take its place.
struct Watermark: Equatable, Sendable {
    let publishedAt: Date
    let payloadSHA256: String
}

/// An edition that passed every check.
struct VerifiedEdition: Sendable {
    let edition: Edition
    let watermark: Watermark
}

/// Verifies in a fixed order: envelope, key, signature, contents, age.
///
/// Nothing inside the payload is parsed until its signature has passed.
struct EditionVerifier: Sendable {
    let trustedKeys: [String: Data]

    /// Trusts the keys compiled into this build.
    static let shipping = EditionVerifier(
        trustedKeys: SteadyishTrustedKeys.base64.compactMapValues { Data(base64Encoded: $0) }
    )

    func verify(
        _ bytes: Data,
        after last: Watermark?,
        now: Date
    ) throws(EditionFailure) -> VerifiedEdition {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: bytes) else {
            throw .malformedEnvelope
        }
        guard let key = trustedKeys[envelope.keyID] else { throw .unknownKey }
        guard Signature.isValid(envelope.signature, for: envelope.payload, key: key) else {
            throw .badSignature
        }
        guard let edition = try? JSONDecoder().decode(Edition.self, from: envelope.payload),
              let publishedAt = WireRules.date(fromInstant: edition.publishedAt)
        else { throw .malformedPayload }

        let mark = Watermark(publishedAt: publishedAt, payloadSHA256: Digest.hex(envelope.payload))
        if publishedAt > now.addingTimeInterval(TimeInterval(WireLimits.futureToleranceSeconds)) {
            throw .fromTheFuture
        }
        if let last, publishedAt < last.publishedAt
            || (publishedAt == last.publishedAt && mark != last) {
            throw .stale
        }
        return VerifiedEdition(edition: edition, watermark: mark)
    }

    private struct Envelope: Decodable {
        let keyID: String
        let payload: Data
        let signature: Data

        enum CodingKeys: String, CodingKey {
            case format, version, payload, signature
            case keyID = "key_id"
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            _ = try c.constant(.format, WireLimits.envelopeFormat)
            _ = try c.whole(.version, WireLimits.version...WireLimits.version)
            keyID = try c.text(.keyID, max: 40)
            payload = try Self.bytes(c, .payload, 1...WireLimits.maxPayloadBytes)
            signature = try Self.bytes(c, .signature, 64...64)
        }

        private static func bytes(
            _ c: KeyedDecodingContainer<CodingKeys>,
            _ key: CodingKeys,
            _ size: ClosedRange<Int>
        ) throws -> Data {
            let text = try c.text(key, max: (size.upperBound + 2) / 3 * 4)
            guard let data = Data(base64Encoded: text), size.contains(data.count) else {
                throw WireError(message: "\(key.rawValue) is not standard base64 of the right size")
            }
            return data
        }
    }
}

/// Ed25519, as RFC 8032 defines it.
enum Signature {
    static func isValid(_ signature: Data, for message: Data, key: Data) -> Bool {
        guard signature.count == 64,
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: key)
        else { return false }
        return publicKey.isValidSignature(signature, for: message)
    }
}

/// SHA-256 checks for editions and clips.
enum Digest {
    static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Strict: an upper-case or short digest never matches.
    static func matches(_ data: Data, _ expected: String) -> Bool {
        WireRules.isDigest(expected) && hex(data) == expected
    }
}
