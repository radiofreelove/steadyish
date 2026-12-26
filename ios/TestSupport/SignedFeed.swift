import CryptoKit
import Foundation

/// A guide signed with a throwaway key.
///
/// Unit tests hand it to the verifier. UI tests hand it to a debug build of the
/// app, which then goes through the same checks as with a real one.
struct SignedFeed: Sendable {
    let envelope: Data
    let publicKey: Data

    static let keyID = "test"

    /// The bundled guide, dated `publishedAt`, with `change` applied to its JSON.
    init(
        publishedAt: Date,
        key: Curve25519.Signing.PrivateKey = .init(),
        change: (inout [String: Any]) throws -> Void = { _ in }
    ) throws {
        var edition = try Self.object(in: "ios/Steadyish/Resources/seed_edition.json")
        edition["published_at"] = Self.instant(publishedAt)
        edition["edition_date"] = String(Self.instant(publishedAt).prefix(10))
        try change(&edition)
        let payload = try JSONSerialization.data(withJSONObject: edition)
        envelope = try JSONSerialization.data(withJSONObject: [
            "format": "steadyish.signed-edition",
            "version": 1,
            "key_id": Self.keyID,
            "payload": payload.base64EncodedString(),
            "signature": try key.signature(for: payload).base64EncodedString(),
        ] as [String: Any])
        publicKey = key.publicKey.rawRepresentation
    }

    /// Cards for a Weekly Drop, taken from the shared test vectors.
    static func weeklyDrop() throws -> [[String: Any]] {
        let vector = try object(in: "test_vectors/edition_valid_triad.json")
        guard let payload = vector["payload"] as? [String: Any],
              let cards = payload["weekly_drop"] as? [[String: Any]]
        else { throw CocoaError(.fileReadCorruptFile) }
        return cards
    }

    /// Reads a file from the repository. Simulators can read the Mac's files.
    static func data(in path: String) throws -> Data {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appending(path: path))
    }

    /// Reads a JSON object from the repository. Simulators can read the Mac's files.
    static func object(in path: String) throws -> [String: Any] {
        guard let json = try JSONSerialization.jsonObject(with: try data(in: path)) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return json
    }

    static func instant(_ date: Date) -> String {
        date.formatted(.iso8601)
    }
}
