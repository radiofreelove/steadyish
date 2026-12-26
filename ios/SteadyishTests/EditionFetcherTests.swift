import CryptoKit
import Foundation
import Testing

@testable import Steadyish

/// Our website, as seen from a test.
actor FakeSite: ByteLoading {
    private var replies: [String: Result<Data, any Error>] = [:]
    private var gate: (stream: AsyncStream<Never>, continuation: AsyncStream<Never>.Continuation)?
    private(set) var requests: [URL] = []

    /// Makes every request wait until `release`.
    func hold() { gate = AsyncStream.makeStream() }

    func release() { gate?.continuation.finish() }

    func serve(_ reply: Result<Data, any Error>, at url: String = SiteConfig.editionFeed) {
        replies[url] = reply
    }

    func load(_ url: URL, limit: Int) async throws -> Data {
        requests.append(url)
        if let gate { for await _ in gate.stream {} }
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
        let found = FileManager.default.enumerator(atPath: url.path)?.compactMap { $0 as? String }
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

    @Test("bulk download skips cached clips and verifies missing ones")
    func bulkDownloadsMissingClips() async throws {
        let firstData = Data("first clip".utf8)
        let secondData = Data("second clip".utf8)
        let thirdData = Data("third clip".utf8)
        let first = asset(for: firstData)
        let second = asset(for: secondData)
        let third = asset(for: thirdData)

        await site.serve(.success(firstData), at: first.url)
        await site.serve(.success(secondData), at: second.url)
        await site.serve(.success(thirdData), at: third.url)

        let fetcher = fetcher()
        _ = try await fetcher.fetchVerifiedAudio(for: first)
        #expect(await fetcher.cachedCount(of: [first, second, third]) == 1)

        let result = await fetcher.downloadAll([first, second, third])
        #expect(result == EditionFetcher.BatchResult(downloaded: 3, total: 3, failed: 0, wasCancelled: false))
        #expect(await fetcher.cachedCount(of: [first, second, third]) == 3)
        #expect(await site.requests.count == 3)
    }

    @Test("bulk download keeps verified clips when another clip fails or has a bad digest")
    func bulkDownloadPartialFailure() async throws {
        let goodData = Data("valid audio".utf8)
        let offlineData = Data("missing audio".utf8)
        let tamperedData = Data("tampered audio".utf8)
        let good = asset(for: goodData)
        let offline = asset(for: offlineData)
        let tampered = asset(for: tamperedData)

        await site.serve(.success(goodData), at: good.url)
        await site.serve(.failure(URLError(.notConnectedToInternet)), at: offline.url)
        await site.serve(.success(Data("wrong bytes".utf8)), at: tampered.url)

        let fetcher = fetcher()
        let result = await fetcher.downloadAll([good, offline, tampered])
        #expect(result == EditionFetcher.BatchResult(downloaded: 1, total: 3, failed: 2, wasCancelled: false))
        #expect(await fetcher.hasClip(good))
        #expect(await !fetcher.hasClip(offline))
        #expect(await !fetcher.hasClip(tampered))
    }

    @Test("bulk download stops cleanly when cancelled")
    func bulkDownloadCancels() async throws {
        let firstData = Data("clip one".utf8)
        let secondData = Data("clip two".utf8)
        let first = asset(for: firstData)
        let second = asset(for: secondData)

        await site.serve(.success(firstData), at: first.url)
        await site.serve(.success(secondData), at: second.url)
        await site.hold()

        let fetcher = fetcher()
        let task = Task {
            await fetcher.downloadAll([first, second])
        }
        while await site.requests.isEmpty { await Task.yield() }
        task.cancel()
        await site.release()
        let result = await task.value
        #expect(result.wasCancelled)
        #expect(await site.requests.count == 1)
    }
}
