import CryptoKit
import Foundation
import Testing

@testable import Steadyish

/// Our website, as seen from a test.
actor FakeSite: ByteLoading {
    private var replies: [String: Result<Data, any Error>] = [:]
    private var gate: (stream: AsyncStream<Never>, continuation: AsyncStream<Never>.Continuation)?
    private(set) var requests: [URL] = []
    private(set) var cancelledCount = 0
    private var throwsOnCancel = false

    /// Makes every request wait until `release`.
    func hold(throwsOnCancel: Bool = false) {
        self.throwsOnCancel = throwsOnCancel
        gate = AsyncStream.makeStream()
    }

    func release() { gate?.continuation.finish() }

    func serve(_ reply: Result<Data, any Error>, at url: String = SiteConfig.editionFeed) {
        replies[url] = reply
    }

    private func recordCancellation() {
        cancelledCount += 1
    }

    func load(_ url: URL, limit: Int) async throws -> Data {
        requests.append(url)
        if let gate {
            await withTaskCancellationHandler {
                for await _ in gate.stream {}
            } onCancel: {
                Task { await self.recordCancellation() }
            }
            if throwsOnCancel, Task.isCancelled {
                throw CancellationError()
            }
        }
        guard let reply = replies[url.absoluteString] else { throw URLError(.cannotFindHost) }
        return try reply.get()
    }
}

/// A folder that lives as long as one test.
final class ScratchFolder {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    /// Every file in the folder, by path.
    var files: [String] {
        let found = FileManager.default.enumerator(atPath: url.path(percentEncoded: false))?.compactMap { $0 as? String }
        return (found ?? []).filter { !$0.isEmpty && URL(filePath: $0).pathExtension != "" }.sorted()
    }
}

@Suite("The guide and the clips")
struct EditionFetcherTests {
    let site = FakeSite()
    let folder: ScratchFolder
    let key = Curve25519.Signing.PrivateKey()
    let today = Date(timeIntervalSince1970: 1_800_000_000)
    let bundled = Watermark(publishedAt: Date(timeIntervalSince1970: 1_790_000_000), payloadSHA256: "")

    init() throws { folder = try ScratchFolder() }

    private func fetcher(now: Date? = nil) -> EditionFetcher {
        let clock = now ?? today
        return EditionFetcher(
            loader: site,
            verifier: EditionVerifier(trustedKeys: [SignedFeed.keyID: key.publicKey.rawRepresentation]),
            folder: folder.url,
            now: { clock }
        )
    }

    private func feed(daysAgo: Double, key other: Curve25519.Signing.PrivateKey? = nil) throws -> Data {
        try SignedFeed(publishedAt: today.addingTimeInterval(-86400 * daysAgo), key: other ?? key).envelope
    }

    // MARK: Guide

    @Test("a good guide is checked, kept, and checked again when it is read back")
    func keepsGoodGuide() async throws {
        await site.serve(.success(try feed(daysAgo: 1)))
        let fresh = try await fetcher().refresh(after: bundled)
        #expect(fresh.watermark.publishedAt == today.addingTimeInterval(-86400))
        #expect(await site.requests.map(\.absoluteString) == [SiteConfig.editionFeed])

        let saved = try #require(await fetcher().saved(after: bundled))
        #expect(saved.guide.edition == fresh.edition)
        #expect(saved.fetchedAt == today)
    }

    @Test("a guide signed by somebody else is refused, and the last one stays")
    func refusesForeignSignature() async throws {
        await site.serve(.success(try feed(daysAgo: 3)))
        let good = try await fetcher().refresh(after: bundled)
        await site.serve(.success(try feed(daysAgo: 1, key: .init())))
        await #expect(throws: FetchProblem.refused) {
            try await fetcher().refresh(after: good.watermark)
        }
        #expect(await fetcher().saved(after: bundled)?.guide.edition == good.edition)
    }

    @Test("an older guide never replaces a newer one")
    func refusesOlderGuide() async throws {
        await site.serve(.success(try feed(daysAgo: 3)))
        let last = Watermark(publishedAt: today.addingTimeInterval(-86400), payloadSHA256: "")
        await #expect(throws: FetchProblem.refused) { try await fetcher().refresh(after: last) }
        #expect(folder.files.isEmpty)
    }

    @Test("a guide older than the one in the app is not used")
    func ignoresGuideOlderThanBundle() async throws {
        await site.serve(.success(try feed(daysAgo: 3)))
        _ = try await fetcher().refresh(after: bundled)
        let newApp = Watermark(publishedAt: today, payloadSHA256: "")
        #expect(await fetcher().saved(after: newApp) == nil)
    }

    @Test("no connection and no guide are different problems", arguments: [
        (URLError(.notConnectedToInternet) as any Error, FetchProblem.offline),
        (URLError(.timedOut), .offline),
        (LoadProblem.status(404), .missing),
        (LoadProblem.tooLarge, .missing),
    ])
    func tellsProblemsApart(error: any Error, expected: FetchProblem) async throws {
        await site.serve(.failure(error))
        await #expect(throws: expected) { try await fetcher().refresh(after: bundled) }
    }

    @Test("a saved guide that somebody changed is ignored")
    func ignoresChangedFile() async throws {
        await site.serve(.success(try feed(daysAgo: 1)))
        _ = try await fetcher().refresh(after: bundled)
        let file = folder.url.appending(path: try #require(folder.files.first))
        var text = try String(contentsOf: file, encoding: .utf8)
        let middle = text.index(text.startIndex, offsetBy: text.count / 2)
        text.replaceSubrange(middle...middle, with: text[middle] == "A" ? "B" : "A")
        try text.write(to: file, atomically: true, encoding: .utf8)
        #expect(await fetcher().saved(after: bundled) == nil)
    }

    // MARK: Clips

    private let clip = Data("not really a recording".utf8)

    private func asset(for data: Data) -> AudioAsset {
        let digest = Digest.hex(data)
        return AudioAsset(
            url: AudioAsset.address(clipID: "level-p3-engine-off", sha256: digest),
            sha256: digest,
            durationSeconds: 90,
            bytes: data.count,
            voiceId: "steadyish-dry-warm-v1",
            codec: "aac-lc-64k-mono-48k"
        )
    }

    @Test("a clip is fetched once, then played from this device")
    func keepsClip() async throws {
        let audio = asset(for: clip)
        await site.serve(.success(clip), at: audio.url)
        #expect(try await fetcher().fetchVerifiedAudio(for: audio) == clip)
        #expect(await fetcher().hasClip(audio))
        #expect(await fetcher().clipBytes() == clip.count)
        await site.serve(.failure(URLError(.notConnectedToInternet)), at: audio.url)
        #expect(try await fetcher().fetchVerifiedAudio(for: audio) == clip)
        #expect(await site.requests.count == 1)
    }

    @Test("a clip with the wrong digest is never kept")
    func refusesWrongClip() async throws {
        let audio = asset(for: clip)
        await site.serve(.success(Data("something else".utf8)), at: audio.url)
        await #expect(throws: FetchProblem.refused) {
            try await fetcher().fetchVerifiedAudio(for: audio)
        }
        #expect(folder.files.isEmpty)
    }

    @Test("a clip that went bad on disk is fetched again")
    func replacesDamagedClip() async throws {
        let audio = asset(for: clip)
        await site.serve(.success(clip), at: audio.url)
        _ = try await fetcher().fetchVerifiedAudio(for: audio)
        let file = folder.url.appending(path: try #require(folder.files.first))
        try Data("damaged".utf8).write(to: file)
        #expect(await !fetcher().hasClip(audio))
        #expect(try await fetcher().fetchVerifiedAudio(for: audio) == clip)
        #expect(await site.requests.count == 2)
    }

    @Test("clip presence checks file metadata for missing, truncated, and wrong-size files")
    func checksClipMetadata() async throws {
        let audio = asset(for: clip)
        #expect(await !fetcher().hasClip(audio))

        await site.serve(.success(clip), at: audio.url)
        _ = try await fetcher().fetchVerifiedAudio(for: audio)
        #expect(await fetcher().hasClip(audio))

        let file = folder.url.appending(path: try #require(folder.files.first))

        try clip.prefix(clip.count - 1).write(to: file)
        #expect(await !fetcher().hasClip(audio))

        try (clip + Data([0])).write(to: file)
        #expect(await !fetcher().hasClip(audio))

        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        #expect(await !fetcher().hasClip(audio))
    }

    @Test("a same-length corrupted clip on disk is still caught and fetched again on playback")
    func replacesSameLengthCorruptedClip() async throws {
        let audio = asset(for: clip)
        await site.serve(.success(clip), at: audio.url)
        _ = try await fetcher().fetchVerifiedAudio(for: audio)

        let file = folder.url.appending(path: try #require(folder.files.first))
        var corrupted = clip
        corrupted[0] ^= 0xFF
        try corrupted.write(to: file)

        #expect(await fetcher().hasClip(audio))
        #expect(try await fetcher().fetchVerifiedAudio(for: audio) == clip)
        #expect(await site.requests.count == 2)
    }

    @Test("checking a max-size clip uses metadata rather than reading and hashing the file")
    func hasClipMetadataFasterThanFullHash() async throws {
        let largeClip = Data(repeating: 0x5A, count: WireLimits.maxAudioBytes)
        let audio = asset(for: largeClip)
        await site.serve(.success(largeClip), at: audio.url)
        let store = fetcher()
        _ = try await store.fetchVerifiedAudio(for: audio)

        let file = folder.url.appending(path: try #require(folder.files.first))
        let iterations = 20

        let metadataStart = ContinuousClock.now
        for _ in 0..<iterations {
            #expect(await store.hasClip(audio))
        }
        let metadataDuration = ContinuousClock.now - metadataStart

        let hashStart = ContinuousClock.now
        for _ in 0..<iterations {
            let data = try Data(contentsOf: file)
            #expect(Digest.matches(data, audio.sha256))
        }
        let hashDuration = ContinuousClock.now - hashStart

        #expect(metadataDuration < hashDuration)
    }

    @Test("clips can be cleared, and clips no guide mentions go by themselves")
    func clearsClips() async throws {
        let old = asset(for: clip)
        let new = asset(for: Data("a newer take".utf8))
        await site.serve(.success(clip), at: old.url)
        await site.serve(.success(Data("a newer take".utf8)), at: new.url)
        _ = try await fetcher().fetchVerifiedAudio(for: old)
        _ = try await fetcher().fetchVerifiedAudio(for: new)
        await fetcher().keepOnly([new])
        #expect(await !fetcher().hasClip(old))
        #expect(await fetcher().hasClip(new))
        await fetcher().clearClips()
        #expect(await fetcher().clipBytes() == 0)
        #expect(folder.files.isEmpty)
    }
}
