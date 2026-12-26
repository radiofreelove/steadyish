import SwiftUI

/// The same reset read out loud, and every word of it.
struct SpokenStrip: View {
    private struct ClipKey: Equatable {
        let stage: AudioPlayerService.Stage
        let clipBytes: Int
        let resetID: String
    }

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
        .task(id: stage == .idle ? ClipKey(stage: stage, clipBytes: model.clipBytes, resetID: "\(reset.id)-\(reset.audio?.sha256 ?? "")") : nil) {
            guard stage == .idle, reset.audio != nil else { return }
            isDownloaded = await model.hasClip(of: reset)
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
            MainPart(
                glyph: .download,
                title: UIText.downloading,
                note: AppCopy.audioDownloadNote,
                isBusy: true,
                act: nil
            )
            KeyRow(
                main: ActionKey(title: UIText.cancel, action: .tap { player.cancelFetch() }),
                other: ActionKey(title: UIText.readAloud, action: .tap(readAloud))
            )
        case .playing, .paused:
            Playing(player: player, runs: stage == .playing, readAloud: readAloud)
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
    var isBusy = false
    /// Nil while it is busy. The key stays down until then.
    let act: (@MainActor () -> Void)?

    var body: some View {
        let width: CGFloat = 64
        let gap: CGFloat = 14
        let layout = look.stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.snug))
            : AnyLayout(HStackLayout(alignment: .top, spacing: gap))
        layout {
            Button { act?() } label: {
                if isBusy {
                    WithGround { ProgressView().tint($0.color(.text)).accessibilityHidden(true) }
                } else {
                    GlyphIcon(glyph, size: 28)
                }
            }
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

/// How far along playback is, with seeking for recordings and paragraph progress for device speech.
private struct Playing: View {
    @State private var scrubbing: TimeInterval?
    let player: AudioPlayerService
    let runs: Bool
    let readAloud: @MainActor () -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.5, paused: !runs)) { _ in
            let duration = player.duration
            let position = min(scrubbing ?? player.position, duration ?? 0)
            let speech = player.speechProgress
            let note: String? = if let duration {
                UIText.playedOf.filling(clock(position), clock(duration))
            } else if let speech {
                "\(UIText.deviceVoice)\n\(UIText.paragraphOf.filling(speech.current, speech.total))"
            } else if player.usesDeviceVoice {
                UIText.deviceVoice
            } else {
                nil
            }
            VStack(alignment: .leading, spacing: Space.snug) {
                MainPart(
                    glyph: runs ? .pause : .play,
                    title: runs ? UIText.pause : UIText.play,
                    note: note
                ) { player.toggle() }
                if let duration {
                    SeekBar(
                        position: position,
                        duration: duration,
                        onScrub: { scrubbing = $0 },
                        onCommit: { time in
                            scrubbing = nil
                            player.seek(to: time)
                        }
                    )
                } else if let speech {
                    ProgressBar(share: Double(speech.current) / Double(max(speech.total, 1)))
                }
            }
        }
        KeyRow(
            main: ActionKey(title: UIText.startOver, glyph: .restart, action: .tap { player.startOver() }),
            other: player.usesDeviceVoice ? nil : ActionKey(title: UIText.readAloud, action: .tap(readAloud))
        )
    }
}

/// Interactive scrubber for recorded audio with 48pt touch height and VoiceOver adjustments.
private struct SeekBar: View {
    @Environment(\.ground) private var ground
    let position: TimeInterval
    let duration: TimeInterval
    let onScrub: (TimeInterval) -> Void
    let onCommit: (TimeInterval) -> Void

    private var share: Double {
        duration > 0 ? min(max(position / duration, 0), 1) : 0
    }

    var body: some View {
        let bar = RoundedRectangle(cornerRadius: 3, style: .continuous)
        let thumbSize: CGFloat = 16
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let travel = max(width - thumbSize, 0)
            ZStack(alignment: .leading) {
                bar
                    .fill(Color(rgb: ground.paint.edge))
                    .frame(height: 6)
                bar
                    .fill(ground.color(.accent))
                    .frame(width: width * CGFloat(share), height: 6)
                Circle()
                    .fill(ground.color(.accent))
                    .overlay { Circle().stroke(Color(rgb: ground.paint.fill), lineWidth: 2) }
                    .frame(width: thumbSize, height: thumbSize)
                    .offset(x: travel * CGFloat(share))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        onScrub(target(for: drag.location.x, in: width))
                    }
                    .onEnded { drag in
                        onCommit(target(for: drag.location.x, in: width))
                    }
            )
        }
        .frame(height: ControlSize.utility)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(UIText.audioProgress)
        .accessibilityValue(UIText.playedOf.filling(clock(position), clock(duration)))
        .accessibilityAdjustableAction { direction in
            let step: TimeInterval = 10
            switch direction {
            case .increment: onCommit(min(position + step, duration))
            case .decrement: onCommit(max(position - step, 0))
            @unknown default: break
            }
        }
    }

    private func target(for x: CGFloat, in width: CGFloat) -> TimeInterval {
        Double(min(max(x / width, 0), 1)) * duration
    }
}

/// Non-interactive progress bar for device speech paragraphs.
private struct ProgressBar: View {
    @Environment(\.ground) private var ground
    let share: Double

    var body: some View {
        let bar = RoundedRectangle(cornerRadius: 3, style: .continuous)
        bar
            .fill(Color(rgb: ground.paint.edge))
            .overlay {
                GeometryReader { proxy in
                    bar.fill(ground.color(.accent)).frame(width: proxy.size.width * CGFloat(min(max(share, 0), 1)))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
    }
}

private func clock(_ seconds: TimeInterval) -> String {
    Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
}
