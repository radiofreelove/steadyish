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
        .onChange(of: model.cachedClipCount) {
            Task { isDownloaded = await model.hasClip(of: reset) }
        }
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
    @Environment(\.ground) private var ground
    @State private var scrubbingTo: TimeInterval?
    let player: AudioPlayerService
    let runs: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !runs)) { _ in
            let duration = player.duration
            let position = min(max(scrubbingTo ?? player.position, 0), duration ?? 0)
            VStack(alignment: .leading, spacing: Space.snug) {
                if let duration {
                    transportRow
                    Track(
                        position: position,
                        duration: duration,
                        onScrub: { target in
                            scrubbingTo = target
                            player.seek(to: target)
                        },
                        onEnd: { target in
                            player.seek(to: target)
                            scrubbingTo = nil
                        }
                    )
                    HStack {
                        Words(clock(position), .stamp, .soft)
                        Spacer()
                        Words(clock(duration), .stamp, .soft)
                    }
                    .accessibilityHidden(true)
                } else {
                    MainPart(
                        glyph: runs ? .pause : .play,
                        title: runs ? UIText.pause : UIText.play,
                        note: nil
                    ) { player.toggle() }
                }
            }
        }
        KeyRow(main: ActionKey(title: UIText.startOver, glyph: .restart, action: .tap { player.startOver() }))
    }

    private var transportRow: some View {
        HStack(spacing: Space.snug) {
            Button { player.skip(by: -15) } label: {
                Image(systemName: "gobackward.15")
                    .font(.system(size: 20, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .buttonStyle(
                KeyStyle(
                    paint: ground.zone.quiet,
                    padding: EdgeInsets(0),
                    minWidth: ControlSize.primaryControl,
                    minHeight: 56,
                    maxWidth: .infinity
                )
            )
            .accessibilityLabel(UIText.skipBack15)

            Button { player.toggle() } label: {
                GlyphIcon(runs ? .pause : .play, size: 28)
            }
            .buttonStyle(
                KeyStyle(
                    paint: ground.mainKey,
                    padding: EdgeInsets(0),
                    minWidth: 72,
                    minHeight: 60
                )
            )
            .accessibilityLabel(runs ? UIText.pause : UIText.play)

            Button { player.skip(by: 15) } label: {
                Image(systemName: "goforward.15")
                    .font(.system(size: 20, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .buttonStyle(
                KeyStyle(
                    paint: ground.zone.quiet,
                    padding: EdgeInsets(0),
                    minWidth: ControlSize.primaryControl,
                    minHeight: 56,
                    maxWidth: .infinity
                )
            )
            .accessibilityLabel(UIText.skipForward15)
        }
    }
}

/// Interactive scrub bar for how much of the recording has played.
private struct Track: View {
    @Environment(\.ground) private var ground
    let position: TimeInterval
    let duration: TimeInterval
    let onScrub: @MainActor (TimeInterval) -> Void
    let onEnd: @MainActor (TimeInterval) -> Void

    private var share: Double {
        min(max(position / max(duration, 1), 0), 1)
    }

    var body: some View {
        let bar = RoundedRectangle(cornerRadius: 3, style: .continuous)
        let thumbSize: CGFloat = 20
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let filled = width * share
            let thumbX = min(max(filled - thumbSize / 2, 0), max(width - thumbSize, 0))
            ZStack(alignment: .leading) {
                bar
                    .fill(Color(rgb: ground.paint.edge))
                    .frame(height: 6)
                bar
                    .fill(ground.color(.accent))
                    .frame(width: filled, height: 6)
                Circle()
                    .fill(ground.color(.accent))
                    .overlay {
                        Circle().strokeBorder(Color(rgb: ground.paint.fill), lineWidth: 3)
                    }
                    .frame(width: thumbSize, height: thumbSize)
                    .offset(x: thumbX)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = min(max(value.location.x / width, 0), 1)
                        onScrub(ratio * duration)
                    }
                    .onEnded { value in
                        let ratio = min(max(value.location.x / width, 0), 1)
                        onEnd(ratio * duration)
                    }
            )
        }
        .frame(height: ControlSize.utility)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(UIText.audioProgress)
        .accessibilityValue(UIText.playedOf.filling(clock(position), clock(duration)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onEnd(min(duration, position + 15))
            case .decrement: onEnd(max(0, position - 15))
            @unknown default: break
            }
        }
    }
}

private func clock(_ seconds: TimeInterval) -> String {
    Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
}
