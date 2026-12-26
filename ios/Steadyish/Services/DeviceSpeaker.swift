import AVFoundation
import MediaPlayer
import UIKit

/// The real speaker, together with everything that can interrupt it.
@MainActor
final class DeviceSpeaker: SoundSystem {
    var onEvent: (@MainActor (SoundEvent) -> Void)?

    private let session = AVAudioSession.sharedInstance()

    init() {
        watchInterruptions()
        watchVoiceOver()
        listenToRemoteControls()
    }

    // MARK: Session

    /// Audible with the mute switch on, because somebody pressed Play.
    ///
    /// The session does not mix with other apps. iOS gives lock screen
    /// controls only to sessions that do not mix.
    func configure() throws {
        try session.setCategory(.playback, mode: .spokenAudio)
    }

    func activate() throws {
        try configure()
        try session.setActive(true)
    }

    func deactivate() {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Tracks

    func open(recording: Data) throws -> any Playback {
        try Recording(recording, onFinish: finished)
    }

    func open(paragraphs: [String]) -> any Playback {
        DeviceVoice(paragraphs, onFinish: finished)
    }

    private var finished: @MainActor () -> Void {
        { [weak self] in self?.onEvent?(.finished) }
    }

    // MARK: Lock screen

    func show(_ nowPlaying: NowPlaying?) {
        var info: [String: Any]?
        if let nowPlaying {
            info = [
                MPMediaItemPropertyTitle: nowPlaying.title,
                MPMediaItemPropertyArtist: AppCopy.appName,
                MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
                MPNowPlayingInfoPropertyElapsedPlaybackTime: nowPlaying.position,
                MPNowPlayingInfoPropertyPlaybackRate: nowPlaying.isPlaying ? 1.0 : 0.0,
            ]
            info?[MPMediaItemPropertyPlaybackDuration] = nowPlaying.duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        let canSeek = nowPlaying?.duration != nil
        let center = MPRemoteCommandCenter.shared()
        center.skipBackwardCommand.isEnabled = canSeek
        center.skipForwardCommand.isEnabled = canSeek
        center.changePlaybackPositionCommand.isEnabled = canSeek
    }

    private func listenToRemoteControls() {
        let center = MPRemoteCommandCenter.shared()
        for (button, command) in [
            (center.playCommand, SoundEvent.Command.play),
            (center.pauseCommand, .pause),
            (center.togglePlayPauseCommand, .toggle),
        ] {
            button.addTarget { @Sendable [weak self] _ in
                Task { @MainActor in self?.onEvent?(.command(command)) }
                return .success
            }
        }
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.isEnabled = false
        center.skipBackwardCommand.addTarget { @Sendable [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in self?.onEvent?(.command(.skipBackward(interval))) }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.isEnabled = false
        center.skipForwardCommand.addTarget { @Sendable [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in self?.onEvent?(.command(.skipForward(interval))) }
            return .success
        }
        center.changePlaybackPositionCommand.isEnabled = false
        center.changePlaybackPositionCommand.addTarget { @Sendable [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let position = positionEvent.positionTime
            Task { @MainActor in self?.onEvent?(.command(.seek(position))) }
            return .success
        }
    }

    // MARK: Interruptions

    private func watchInterruptions() {
        observe(AVAudioSession.interruptionNotification) { note in
            let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            return kind == AVAudioSession.InterruptionType.began.rawValue ? .interrupted : nil
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { _ in .finished }
        observe(AVAudioSession.routeChangeNotification) { note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let unplugged = AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            return reason == unplugged ? .headphonesUnplugged : nil
        }
    }

    private func watchVoiceOver() {
        observe(UIAccessibility.voiceOverStatusDidChangeNotification) { _ in .voiceOverStarted }
        observe(UIAccessibility.elementFocusedNotification) { _ in .voiceOverMoved }
    }

    private func observe(
        _ name: Notification.Name,
        event: @escaping @Sendable (Notification) -> SoundEvent?
    ) {
        NotificationCenter.default.addObserver(
            forName: name,
            object: nil,
            queue: .main
        ) { @Sendable [weak self] note in
            guard let event = event(note) else { return }
            MainActor.assumeIsolated {
                let isAboutVoiceOver = event == .voiceOverStarted || event == .voiceOverMoved
                if isAboutVoiceOver, !UIAccessibility.isVoiceOverRunning { return }
                self?.onEvent?(event)
            }
        }
    }
}

/// A downloaded clip.
@MainActor
private final class Recording: NSObject, Playback, AVAudioPlayerDelegate {
    private let player: AVAudioPlayer
    private let onFinish: @MainActor () -> Void
    private var isStopped = false

    init(_ clip: Data, onFinish: @escaping @MainActor () -> Void) throws {
        player = try AVAudioPlayer(data: clip, fileTypeHint: AVFileType.m4a.rawValue)
        self.onFinish = onFinish
        super.init()
        player.delegate = self
        player.prepareToPlay()
    }

    var duration: TimeInterval? { player.duration }
    var position: TimeInterval { player.currentTime }

    func play() { player.play() }
    func pause() { player.pause() }
    func rewind() { player.currentTime = 0 }
    func seek(to time: TimeInterval) { player.currentTime = min(max(time, 0), player.duration) }

    func stop() {
        isStopped = true
        player.stop()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if !isStopped { onFinish() }
        }
    }
}

/// The device reading a text, one paragraph at a time.
@MainActor
private final class DeviceVoice: NSObject, Playback, AVSpeechSynthesizerDelegate {
    private let paragraphs: [String]
    private let onFinish: @MainActor () -> Void
    private let synthesizer = AVSpeechSynthesizer()
    private var unread = 0
    private var isPlaying = false

    init(_ paragraphs: [String], onFinish: @escaping @MainActor () -> Void) {
        self.paragraphs = paragraphs
        self.onFinish = onFinish
        super.init()
        synthesizer.delegate = self
    }

    let duration: TimeInterval? = nil
    let position: TimeInterval = 0

    func play() {
        isPlaying = true
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
        } else if !synthesizer.isSpeaking {
            speak()
        }
    }

    func pause() {
        isPlaying = false
        synthesizer.pauseSpeaking(at: .word)
    }

    func rewind() {
        let wasPlaying = isPlaying
        stop()
        if wasPlaying { play() }
    }

    func seek(to time: TimeInterval) {}

    func stop() {
        isPlaying = false
        unread = 0
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func speak() {
        unread = paragraphs.count
        for paragraph in paragraphs {
            let utterance = AVSpeechUtterance(string: paragraph)
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
            utterance.postUtteranceDelay = 0.9
            utterance.prefersAssistiveTechnologySettings = true
            synthesizer.speak(utterance)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            unread -= 1
            if unread == 0 {
                isPlaying = false
                onFinish()
            }
        }
    }
}
