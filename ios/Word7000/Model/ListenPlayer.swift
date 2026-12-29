import AVFoundation
import MediaPlayer
import SwiftUI
import Word7000Core

/// Plays a round of words for listening only: the word, two seconds to think,
/// its meaning, the example. Goes on with the screen locked, and answers the
/// lock screen's and the headphones' buttons.
@MainActor
@Observable
final class ListenPlayer: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    struct Item: Identifiable, Equatable {
        var id: String
        var prompt: String
        var promptLanguage: String
        var answer: String
        var answerLanguage: String
        var example: String
        var exampleTranslation: String
    }

    /// How much of the word has been heard so far.
    enum Stage: Int { case word, meaning, example }

    private(set) var items: [Item] = []
    private(set) var index = 0
    private(set) var stage = Stage.word
    private(set) var playing = false
    private(set) var finished = false

    var current: Item? { items.indices.contains(index) ? items[index] : nil }
    /// 0 at the first word, 1 once the last is over: how far the tape has run.
    var fraction: Double {
        guard !items.isEmpty else { return 0 }
        return finished ? 1 : (Double(index) + Double(stage.rawValue) / 3) / Double(items.count)
    }

    @ObservationIgnored private var preferences = SpeechPreferences()
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var utterance: AVSpeechUtterance?
    @ObservationIgnored private var clipPlayer: AVAudioPlayer?
    /// Whoever waits for the line being read.
    @ObservationIgnored private var waiting: (id: UUID, continuation: CheckedContinuation<Void, Never>)?
    /// Silence under the pauses: with nothing playing, iOS suspends a locked
    /// app before the next word comes.
    @ObservationIgnored private var silence: AVAudioPlayer?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var artwork: MPMediaItemArtwork?

    private static let thinking = Duration.seconds(2)
    /// A test that measures the example keeps it on the page.
    private static let between: Duration = ProcessInfo.processInfo.arguments.contains("-uiTestingListenHold")
        ? .seconds(600) : .seconds(1)

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: Controls

    func start(_ items: [Item], preferences: SpeechPreferences, artwork image: UIImage?) {
        guard !items.isEmpty else { return }
        self.items = items
        self.preferences = preferences
        artwork = image.map(Self.artwork)
        index = 0
        Speaker.shared.stop()
        listenToSystem()
        play()
    }

    /// Goes on from the start of the word it stopped at.
    func play() {
        guard !items.isEmpty, !playing else { return }
        if finished { finished = false; index = 0 }
        playing = true
        begin()
    }

    func pause() {
        guard playing else { return }
        playing = false
        halt()
        silence?.pause()
        showNowPlaying()
    }

    func toggle() { playing ? pause() : play() }

    func next() {
        guard index + 1 < items.count else { finish(); return }
        jump(to: index + 1)
    }

    func previous() { jump(to: finished ? items.count - 1 : max(0, index - 1)) }

    /// The page closed: everything is given back to the iPhone.
    func close() {
        playing = false
        halt()
        silence?.stop()
        silence = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        let center = MPRemoteCommandCenter.shared()
        for command in Self.commands(center) { command.removeTarget(nil) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        Self.release()
    }

    private func jump(to target: Int) {
        halt()
        finished = false
        index = target
        stage = .word
        if playing { begin() } else { showNowPlaying() }
    }

    private func finish() {
        halt()
        playing = false
        finished = true
        silence?.pause()
        showNowPlaying()
        Self.release()
    }

    private nonisolated static func release() {
        WordAudioSession.queue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // MARK: The round

    private func begin() {
        halt()
        stage = .word
        showNowPlaying()
        run = Task { [weak self] in
            // Not mixed with other sound: that is what gives the lock
            // screen and the headphones these controls.
            do { try await WordAudioSession.activate(recording: false) } catch { self?.pause(); return }
            guard !Task.isCancelled else { return }
            self?.playSilence()
            while let self, !Task.isCancelled, let item = self.current {
                self.stage = .word
                self.showNowPlaying()
                await self.say(item.prompt, language: item.promptLanguage)
                guard await Self.wait(Self.thinking) else { return }
                self.stage = .meaning
                self.showNowPlaying()
                await self.say(item.answer, language: item.answerLanguage)
                guard await Self.wait(.milliseconds(500)) else { return }
                self.stage = .example
                await self.say(item.example, language: item.promptLanguage)
                guard await Self.wait(Self.between) else { return }
                guard self.index + 1 < self.items.count else { self.finish(); return }
                self.index += 1
            }
        }
    }

    /// False when the round was stopped meanwhile.
    private static func wait(_ time: Duration) async -> Bool {
        try? await Task.sleep(for: time)
        return !Task.isCancelled
    }

    private func halt() {
        run?.cancel()
        run = nil
        hush()
    }

    /// Ends the line being read, whoever waits for it goes on.
    private func hush() {
        clipPlayer?.stop()
        clipPlayer = nil
        utterance = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        let waiter = waiting
        waiting = nil
        waiter?.continuation.resume()
    }

    /// Reads one line to its end, in the app's own voice where there is one.
    private func say(_ text: String, language: String) async {
        guard !Task.isCancelled, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var clip: Data?
        if preferences.appVoices ?? true {
            clip = ScenarioVoice.clip(for: text, language: language) ?? VoiceLibrary.shared.clip(for: text, language: language)
            if clip == nil { clip = await VoiceLibrary.shared.fetch(text, language: language, within: 1.5) }
        }
        if Speaker.shared.voices.isEmpty { await Speaker.shared.refreshVoices() }
        // Stopped while the clip was fetched. From here to the wait below
        // nothing suspends, so `halt` always finds who is waiting.
        guard !Task.isCancelled else { return }
        await withCheckedContinuation { continuation in
            waiting = (UUID(), continuation)
            let speed = Float(preferences.speed.multiplier)
            if let clip, let player = try? AVAudioPlayer(data: clip) {
                player.delegate = self
                if speed != 1 { player.enableRate = true; player.rate = speed }
                clipPlayer = player
                if player.play() { return }
                clipPlayer = nil
            }
            let line = AVSpeechUtterance(string: text)
            line.voice = Speaker.shared.selectedVoice(language: language, preferences: preferences)
                .flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: language)
            line.rate = min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * speed * 0.96))
            utterance = line
            synthesizer.speak(line)
        }
    }

    private func lineEnded() {
        clipPlayer = nil
        utterance = nil
        let waiter = waiting
        waiting = nil
        waiter?.continuation.resume()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in if clipPlayer === player { lineEnded() } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.utterance === utterance { lineEnded() } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.utterance === utterance { lineEnded() } }
    }

    private func playSilence() {
        if silence == nil {
            silence = try? AVAudioPlayer(data: Self.silentSecond)
            silence?.numberOfLoops = -1
        }
        silence?.play()
    }

    /// One second of silence, as a WAV file.
    private static let silentSecond: Data = {
        let rate: UInt32 = 8_000, bytes = rate * 2
        var data = Data("RIFF".utf8)
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        add(36 + bytes)
        data.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        data.append(Data("data".utf8))
        add(bytes)
        data.append(Data(count: Int(bytes)))
        return data
    }()

    // MARK: Lock screen, headphones, calls

    private static func commands(_ center: MPRemoteCommandCenter) -> [MPRemoteCommand] {
        [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand, center.nextTrackCommand, center.previousTrackCommand]
    }

    private func listenToSystem() {
        guard observers.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ action: @escaping @MainActor @Sendable (ListenPlayer) -> Void) {
            command.isEnabled = true
            command.addTarget { @Sendable [weak self] _ in
                Task { @MainActor in if let self { action(self) } }
                return .success
            }
        }
        on(center.playCommand) { $0.play() }
        on(center.pauseCommand) { $0.pause() }
        on(center.togglePlayPauseCommand) { $0.toggle() }
        on(center.nextTrackCommand) { $0.next() }
        on(center.previousTrackCommand) { $0.previous() }
        let session = AVAudioSession.sharedInstance()
        observers = [
            // A call or an alarm: it stays paused until asked for again.
            NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { @Sendable [weak self] note in
                let kind = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
                guard kind == .began else { return }
                Task { @MainActor in self?.pause() }
            },
            // Headphones pulled out: not on the loudspeaker in a quiet train.
            NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { @Sendable [weak self] note in
                let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
                guard reason == .oldDeviceUnavailable else { return }
                Task { @MainActor in self?.pause() }
            },
        ]
    }

    private func showNowPlaying() {
        guard let item = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.prompt,
            // The meaning only once it has been said.
            MPMediaItemPropertyArtist: stage == .word && !finished ? L.t("單字貓", "WordCat") : item.answer,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: index,
            MPNowPlayingInfoPropertyPlaybackQueueCount: items.count,
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Not on the main actor: iOS asks for the picture on a queue of its own.
    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
