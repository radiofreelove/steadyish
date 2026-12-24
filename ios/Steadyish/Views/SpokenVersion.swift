import SwiftUI

/// A reset read out loud, with every word of it below.
struct SpokenVersion: View {
    @Environment(\.theme) private var theme
    @State private var isDownloaded = false
    @State private var isUnfolded = false
    let model: AppModel
    let reset: ResetItem

    private var player: AudioPlayerService { model.player }
    private var stage: AudioPlayerService.Stage { player.stage(for: reset) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            SectionTitle(UIText.spokenVersion)
            Card {
                VStack(alignment: .leading, spacing: Space.snug) {
                    controls
                    DisclosureGroup(UIText.transcript, isExpanded: $isUnfolded) {
                        VStack(alignment: .leading, spacing: Space.base) {
                            ForEach(Array(reset.paragraphs.enumerated()), id: \.offset) { _, words in
                                Text(words)
                            }
                        }
                    }
                    .disclosureGroupStyle(FoldStyle())
                    .accessibilityElement(children: .contain)
                }
                .padding(theme.cardPadding)
            }
        }
        .task(id: stage) { isDownloaded = await model.hasClip(of: reset) }
    }

    @ViewBuilder private var controls: some View {
        switch stage {
        case .idle where reset.audio == nil:
            Text(UIText.noRecording)
            ActionRow { readAloud.buttonStyle(MainButtonStyle()) } other: {}
        case .idle:
            if !isDownloaded {
                Text(AppCopy.audioDownloadNote).foregroundStyle(theme.textSecondary)
            }
            ActionRow { play.buttonStyle(MainButtonStyle()) } other: {
                readAloud.buttonStyle(QuietButtonStyle())
            }
        case .fetching:
            HStack(spacing: Space.snug) {
                ProgressView()
                Text(UIText.downloading)
            }
            .accessibilityElement(children: .combine)
            ActionRow { readAloud.buttonStyle(QuietButtonStyle()) } other: {}
        case .playing, .paused:
            Progress(player: player, isRunning: stage == .playing)
            ActionRow {
                Button(stage == .playing ? UIText.pause : UIText.play) { player.toggle() }
                    .buttonStyle(MainButtonStyle())
            } other: {
                Button(UIText.startOver) { player.startOver() }.buttonStyle(QuietButtonStyle())
            }
        case .failed(.offline), .failed(.missing):
            Text(UIText.audioOffline)
            ActionRow { readAloud.buttonStyle(MainButtonStyle()) } other: {
                play.buttonStyle(QuietButtonStyle())
            }
        case .failed(.refused):
            Text(UIText.audioRejected)
            ActionRow { readAloud.buttonStyle(MainButtonStyle()) } other: {}
        }
    }

    private var play: some View {
        Button(isDownloaded ? UIText.play : UIText.downloadAndPlay) {
            Task { await player.play(reset) }
        }
    }

    private var readAloud: some View {
        Button(UIText.readAloud) { player.readAloud(reset) }
    }

    /// A bar and two times. The device's own voice cannot say how long it
    /// needs, so it gets neither.
    private struct Progress: View {
        @Environment(\.theme) private var theme
        let player: AudioPlayerService
        let isRunning: Bool

        var body: some View {
            if let duration = player.duration {
                TimelineView(.animation(minimumInterval: 0.5, paused: !isRunning)) { _ in
                    let position = min(player.position, duration)
                    VStack(alignment: .leading, spacing: Space.tight) {
                        ProgressView(value: position, total: duration)
                            .tint(theme.accent)
                            .accessibilityHidden(true)
                        Text(UIText.playedOf.filling(clock(position), clock(duration)))
                            .textStyle(.status)
                    }
                }
            }
        }

        private func clock(_ seconds: TimeInterval) -> String {
            Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
        }
    }
}
