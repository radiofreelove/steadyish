import SwiftUI

/// The same reset read out loud, and every word of it.
struct SpokenStrip: View {
    @State private var isDownloaded = false
    let model: AppModel
    let reset: ResetItem

    private var player: AudioPlayerService { model.player }
    private var stage: AudioPlayerService.Stage { player.stage(for: reset) }

    var body: some View {
        Board(
            role: .block,
            radius: Radius.panel,
            padding: EdgeInsets(top: 14, leading: 14, bottom: Space.tight, trailing: 14)
        ) {
            VStack(alignment: .leading, spacing: Space.snug) {
                controls
                Fold(title: UIText.transcript) {
                    VStack(alignment: .leading, spacing: Space.base) {
                        ForEach(Array(reset.paragraphs.enumerated()), id: \.offset) { Words($0.element) }
                    }
                }
            }
        }
        .task(id: stage) { isDownloaded = await model.hasClip(of: reset) }
    }

    @ViewBuilder private var controls: some View {
        switch stage {
        case .idle where reset.audio == nil:
            MainPart(glyph: .speaker, title: UIText.readAloud, note: UIText.noRecording, act: readAloud)
        case .idle where isDownloaded:
            MainPart(glyph: .play, title: UIText.play, note: length, act: play)
            readAloudKey
        case .idle:
            MainPart(glyph: .download, title: UIText.downloadAndPlay, note: AppCopy.audioDownloadNote, act: play)
            readAloudKey
        case .fetching:
            MainPart(glyph: .download, title: UIText.downloading, note: AppCopy.audioDownloadNote, act: nil)
            readAloudKey
        case .playing, .paused:
            Playing(player: player, runs: stage == .playing)
        case .failed(.offline), .failed(.missing):
            MainPart(glyph: .speaker, title: UIText.readAloud, note: UIText.audioOffline, act: readAloud)
            KeyRow(main: ActionKey(title: UIText.downloadAndPlay, glyph: .download, action: .tap(play)))
        case .failed(.refused):
            MainPart(glyph: .speaker, title: UIText.readAloud, note: UIText.audioRejected, act: readAloud)
        case .playbackFailed:
            MainPart(
                glyph: .restart,
                title: UIText.retry,
                note: UIText.audioUnavailable,
                act: player.usesDeviceVoice ? readAloud : play
            )
            if !player.usesDeviceVoice {
                readAloudKey
            }
        }
    }

    private var readAloudKey: some View {
        KeyRow(main: ActionKey(title: UIText.readAloud, action: .tap(readAloud)))
    }

    private var length: String {
        clock(TimeInterval(reset.audio?.durationSeconds ?? reset.durationSeconds))
    }

    private func play() { Task { await player.play(reset) } }

    private func readAloud() { player.readAloud(reset) }
}

/// The one key of the strip, with what it does and what to expect beside it.
private struct MainPart: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let glyph: Glyph
    let title: String
    let note: String?
    /// Nil while it is busy. The key stays down until then.
    let act: (@MainActor () -> Void)?

    var body: some View {
        let width: CGFloat = 64
        let gap: CGFloat = 14
        let layout = look.stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(alignment: .top, spacing: gap))
        layout {
            Button { act?() } label: { GlyphIcon(glyph, size: 28) }
                .buttonStyle(
                    KeyStyle(
                        paint: ground.mainKey,
                        isOn: act == nil,
                        padding: EdgeInsets(0),
                        minWidth: width,
                        minHeight: 56
                    )
                )
                .disabled(act == nil)
                .accessibilityLabel(title)
            VStack(alignment: .leading, spacing: 3) {
                Words(title, .label).accessibilityHidden(true)
                if let note { Words(note, .note, .soft) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transformEnvironment(\.ground) { $0.room -= look.stacks ? 0 : width + gap }
        }
    }
}

/// How far along it is. The device's own voice cannot say how long it needs, so
/// it gets neither a time nor a bar.
private struct Playing: View {
    let player: AudioPlayerService
    let runs: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !runs)) { _ in
            let duration = player.duration
            let position = min(player.position, duration ?? 0)
            VStack(alignment: .leading, spacing: Space.snug) {
                MainPart(
                    glyph: runs ? .pause : .play,
                    title: runs ? UIText.pause : UIText.play,
                    note: duration.map { UIText.playedOf.filling(clock(position), clock($0)) }
                ) { player.toggle() }
                if let duration { Track(share: position / max(duration, 1)) }
            }
        }
        KeyRow(main: ActionKey(title: UIText.startOver, glyph: .restart, action: .tap { player.startOver() }))
    }
}

/// How much of the recording has played.
private struct Track: View {
    @Environment(\.ground) private var ground
    let share: Double

    var body: some View {
        let bar = RoundedRectangle(cornerRadius: 3, style: .continuous)
        bar
            .fill(Color(rgb: ground.paint.edge))
            .overlay {
                GeometryReader { proxy in
                    bar.fill(ground.color(.accent)).frame(width: proxy.size.width * min(max(share, 0), 1))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
    }
}

private func clock(_ seconds: TimeInterval) -> String {
    Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
}
