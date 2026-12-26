import Foundation

/// Fetches bytes from our own website.
protocol ByteLoading: Sendable {
    func load(_ url: URL, limit: Int) async throws -> Data
}

/// Why there is nothing new to use.
enum FetchProblem: Error, Equatable, Sendable {
    /// No connection, or no answer.
    case offline
    /// The website answered, and not with the file.
    case missing
    /// A file came back and did not pass the checks.
    case refused
}

/// Makes the only two kinds of request this app ever makes, and checks every
/// byte that comes back before anything else sees it.
///
/// Files live in the caches folder. iOS leaves that out of backups and may
/// empty it, so nothing here is personal and everything can be fetched again.
actor EditionFetcher {
    struct Saved: Sendable {
        let guide: VerifiedEdition
        let fetchedAt: Date
    }

    private let loader: any ByteLoading
    private let verifier: EditionVerifier
    private let guideFile: URL
    private let clipFolder: URL
    private let now: @Sendable () -> Date

    init(
        loader: any ByteLoading,
        verifier: EditionVerifier = .shipping,
        folder: URL = .cachesDirectory,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.loader = loader
        self.verifier = verifier
        self.now = now
        guideFile = folder.appending(path: "edition_cache_v1.json")
        clipFolder = folder.appending(path: "audio")
    }

    // MARK: Guide

    /// The guide as it arrived, still signed, and when that was.
    private struct Envelope: Codable {
        let fetchedAt: Date
        let bytes: Data
    }

    /// The last guide on this device, if it passes every check again and is
    /// not older than `floor`.
    func saved(after floor: Watermark) -> Saved? {
        guard let file = try? Data(contentsOf: guideFile),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: file),
              let guide = try? verifier.verify(envelope.bytes, after: floor, now: now())
        else { return nil }
        return Saved(guide: guide, fetchedAt: envelope.fetchedAt)
    }

    /// Asks the website for its guide.
    func refresh(after last: Watermark) async throws(FetchProblem) -> VerifiedEdition {
        // The signed payload grows by a third as base64, plus its wrapping.
        let bytes = try await fetch(SiteConfig.editionFeed, limit: WireLimits.maxPayloadBytes * 3 / 2)
        guard let guide = try? verifier.verify(bytes, after: last, now: now()) else {
            throw .refused
        }
        // A full disk only means the same guide is fetched again next time.
        try? JSONEncoder().encode(Envelope(fetchedAt: now(), bytes: bytes))
            .write(to: guideFile, options: .atomic)
        return guide
    }

    // MARK: Clips

    /// Progress of a batch audio download.
    struct BatchProgress: Equatable, Sendable {
        let completed: Int
        let total: Int
    }

    /// Outcome of a batch audio download.
    struct BatchResult: Equatable, Sendable {
        let downloaded: Int
        let total: Int
        let failed: Int
        let wasCancelled: Bool
    }

    /// Whether playing `audio` would need no connection.
    func hasClip(_ audio: AudioAsset) -> Bool {
        savedClip(audio) != nil
    }

    /// How many of `clips` are already on this device and still intact.
    func cachedCount(of clips: [AudioAsset]) -> Int {
        clips.filter { savedClip($0) != nil }.count
    }

    /// The recording, from this device if it is here and still intact.
    ///
    /// A download is hashed first and saved second, so a clip that does not
    /// match the signed guide never reaches the disk or the player.
    func fetchVerifiedAudio(for audio: AudioAsset) async throws(FetchProblem) -> Data {
        if let clip = savedClip(audio) { return clip }
        let clip = try await fetch(audio.url, limit: WireLimits.maxAudioBytes)
        guard Digest.matches(clip, audio.sha256) else { throw .refused }
        try? FileManager.default.createDirectory(at: clipFolder, withIntermediateDirectories: true)
        try? clip.write(to: file(for: audio), options: .atomic)
        return clip
    }

    /// Fetches every missing clip one at a time, verifying each digest before
    /// saving. Already-cached clips are skipped, and cancellation stops cleanly
    /// while leaving verified clips on disk.
    func downloadAll(
        _ clips: [AudioAsset],
        onProgress: @Sendable (BatchProgress) async -> Void = { _ in }
    ) async -> BatchResult {
        let total = clips.count
        var completed = 0
        var missing: [AudioAsset] = []
        for clip in clips {
            if savedClip(clip) != nil {
                completed += 1
            } else {
                missing.append(clip)
            }
        }
        await onProgress(BatchProgress(completed: completed, total: total))

        var failed = 0
        var wasCancelled = false
        for clip in missing {
            if Task.isCancelled {
                wasCancelled = true
                break
            }
            do {
                _ = try await fetchVerifiedAudio(for: clip)
                completed += 1
            } catch {
                if Task.isCancelled {
                    wasCancelled = true
                    break
                }
                failed += 1
            }
            await onProgress(BatchProgress(completed: completed, total: total))
        }

        return BatchResult(
            downloaded: completed,
            total: total,
            failed: failed,
            wasCancelled: wasCancelled
        )
    }

    /// Space the clips take up.
    func clipBytes() -> Int {
        clipFiles().reduce(0) { sum, file in
            sum + ((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
    }

    func clearClips() {
        keepOnly([])
    }

    /// Deletes clips that the current guide no longer mentions.
    func keepOnly(_ clips: [AudioAsset]) {
        let wanted = Set(clips.map { file(for: $0).lastPathComponent })
        for file in clipFiles() where !wanted.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func savedClip(_ audio: AudioAsset) -> Data? {
        guard let clip = try? Data(contentsOf: file(for: audio)),
              Digest.matches(clip, audio.sha256)
        else { return nil }
        return clip
    }

    private func file(for audio: AudioAsset) -> URL {
        clipFolder.appending(path: "\(audio.sha256).m4a")
    }

    private func clipFiles() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: clipFolder,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
    }

    // MARK: Network

    private func fetch(_ address: String, limit: Int) async throws(FetchProblem) -> Data {
        guard let url = URL(string: address) else { throw .refused }
        do {
            return try await loader.load(url, limit: limit)
        } catch is LoadProblem {
            throw .missing
        } catch {
            throw .offline
        }
    }
}

/// An answer the app will not read.
enum LoadProblem: Error, Equatable {
    case status(Int)
    case tooLarge
}
