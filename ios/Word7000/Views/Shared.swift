import AVFoundation
import Observation
import SwiftUI
import Word7000Core

enum WordAudioSession {
    static let queue = DispatchQueue(label: "word7000.speech-audio", qos: .userInitiated)

    static func activate(recording: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(recording ? .playAndRecord : .playback,
                                            mode: recording ? .default : .spokenAudio,
                                            options: recording ? [.defaultToSpeaker] : [])
                    try session.setActive(true)
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    static func release() {
        queue.async { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}

/// Reads aloud: the app's own voices where a line has one (ScenarioVoice,
/// VoiceLibrary), the iPhone's reader for the rest. Works offline.
@MainActor
@Observable
final class Speaker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = Speaker()
    private(set) var activeText: String?
    private(set) var activeLanguage: String?
    /// What is being read is read slowly, on request (SlowSpeakButton).
    private(set) var activeSlow = false
    /// What is being read is one of the app's own voices, not the iPhone's.
    private(set) var activeOwnVoice = false
    private(set) var voices: [SpeechVoiceOption] = []
    @ObservationIgnored private var voicesTask: Task<[SpeechVoiceOption], Never>?
    @ObservationIgnored private var activeUtterance: AVSpeechUtterance?
    /// A line in one of the app's own voices, playing instead of the reader.
    @ObservationIgnored private var activePlayer: AVAudioPlayer?
    @ObservationIgnored private var speechID: UUID?
    @ObservationIgnored private var followsSilentSwitch = false
    @ObservationIgnored private let audioQueue = WordAudioSession.queue
    @ObservationIgnored
    private let synthesizer = AVSpeechSynthesizer()
    /// What has the microphone open (a recorder, a listener). While anything
    /// does, nothing is read aloud, so a question or model reply still on
    /// its way never ends up in the learner's own recording.
    @ObservationIgnored private var microphones: Set<ObjectIdentifier> = []

    /// `owner` opens or closes the microphone; opening it stops any reading at once.
    func microphone(_ owner: AnyObject, open: Bool) {
        let id = ObjectIdentifier(owner)
        if open {
            microphones.insert(id)
            stop()
        } else {
            microphones.remove(id)
        }
    }

    override init() {
        super.init()
        synthesizer.delegate = self
        // A voice downloaded in Settings is used as soon as iOS has it,
        // wherever the learner is, without opening the app again.
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in await Speaker.shared.refreshVoices(fresh: true) }
        }
    }

    /// Reads the installed voices again; `fresh` does not wait on a reading
    /// already under way, which may predate a voice just downloaded.
    func refreshVoices(fresh: Bool = false) async {
        if !fresh, let task = voicesTask { voices = await task.value; return }
        let task = Task.detached(priority: .utility) { () -> [SpeechVoiceOption] in
            var options: [SpeechVoiceOption] = []
            for voice in AVSpeechSynthesisVoice.speechVoices() {
                guard !voice.voiceTraits.contains(.isNoveltyVoice),
                      !voice.voiceTraits.contains(.isPersonalVoice) else { continue }
                options.append(SpeechVoiceOption(id: voice.identifier, name: voice.name,
                                                language: voice.language, quality: Int(voice.quality.rawValue)))
            }
            options.sort { a, b in
                if a.name == b.name { return a.id < b.id }
                return a.name < b.name
            }
            return options
        }
        voicesTask = task
        voices = await task.value
        if voicesTask == task { voicesTask = nil }
    }

    func selectedVoice(language: String, preferences: SpeechPreferences) -> SpeechVoiceOption? {
        SpeechVoiceSelection.preferred(voices, language: language, selectedID: preferences.voiceID(for: language),
                                       systemDefaultID: AVSpeechSynthesisVoice(language: language)?.identifier)
    }

    /// Slowly: a pace to follow each sound at, still natural to hear.
    private static let slowPace: Float = 0.68

    /// `automatic`: read without being asked, so the iPhone's silent switch
    /// keeps it quiet; a tapped speaker is heard either way.
    func speak(_ text: String, language: String = "en-US", preferences: SpeechPreferences = SpeechPreferences(), slow: Bool = false,
               automatic: Bool = false) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, microphones.isEmpty else { return }
        // The same key again stops it; the other key starts over at its pace.
        if activeText == text, activeLanguage == language, activeSlow == slow { stop(); return }
        stop()
        let id = UUID()
        speechID = id
        activeText = text
        activeLanguage = language
        activeSlow = slow
        followsSilentSwitch = automatic
        // A line with a voice of its own plays that, unless the learner
        // chose the iPhone's voices for everything.
        let rate = slow ? Self.slowPace : Float(preferences.speed.multiplier)
        let ownVoices = preferences.appVoices ?? true
        if ownVoices, let clip = ScenarioVoice.clip(for: text, language: language) ?? VoiceLibrary.shared.clip(for: text, language: language) {
            play(clip, id: id, rate: rate) { [weak self] in self?.read(text, language: language, preferences: preferences, slow: slow, id: id) }
            return
        }
        Task { [weak self] in
          guard let self else { return }
          // An example sentence not on the phone yet is waited for, briefly.
          if ownVoices, let clip = await VoiceLibrary.shared.fetch(text, language: language, within: 1.5) {
              guard speechID == id else { return }
              play(clip, id: id, rate: rate) { [weak self] in self?.read(text, language: language, preferences: preferences, slow: slow, id: id) }
              return
          }
          read(text, language: language, preferences: preferences, slow: slow, id: id)
        }
    }

    /// Quietly: silent when the iPhone is, and mixed with whatever plays.
    private nonisolated static func openSession(quietly: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if quietly {
            try session.setCategory(.ambient, mode: .default)
        } else {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        }
        try session.setActive(true)
    }

    /// The iPhone reads the line.
    private func read(_ text: String, language: String, preferences: SpeechPreferences, slow: Bool, id: UUID) {
        let quietly = followsSilentSwitch
        Task { [weak self] in
          guard let self, self.speechID == id else { return }
          if voices.isEmpty { await refreshVoices() }
          guard speechID == id else { return }
          let voiceID = selectedVoice(language: language, preferences: preferences)?.id
          audioQueue.async { [weak self] in
            do {
                try Self.openSession(quietly: quietly)
            } catch {
                Task { @MainActor in if self?.speechID == id { self?.stop() } }
                return
            }
            Task { @MainActor in
                guard let self, self.speechID == id else { return }
                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = voiceID.flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? AVSpeechSynthesisVoice(language: language)
                let isolatedWord = language.hasPrefix("en")
                    ? text.split(whereSeparator: { $0.isWhitespace }).count == 1 && text.count < 30 : text.count <= 4
                let rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? Self.slowPace : Float(preferences.speed.multiplier)) * (isolatedWord ? 0.94 : 1)
                utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, max(AVSpeechUtteranceMinimumSpeechRate, rate))
                utterance.pitchMultiplier = 1
                // Not the Spoken Content settings: those can swap in a
                // robotic screen-reader voice and its fast pace.
                self.activeUtterance = utterance
                self.synthesizer.speak(utterance)
            }
          }
        }
    }

    /// Plays a voiced line at `rate` (Settings' reading speed, or slowly);
    /// a clip that cannot be played is left to `fallback`.
    private func play(_ clip: Data, id: UUID, rate: Float, fallback: @escaping @MainActor () -> Void) {
        let quietly = followsSilentSwitch
        audioQueue.async { [weak self] in
            do {
                try Self.openSession(quietly: quietly)
            } catch {
                Task { @MainActor in if self?.speechID == id { self?.stop() } }
                return
            }
            Task { @MainActor in
                guard let self, self.speechID == id else { return }
                guard let player = try? AVAudioPlayer(data: clip) else { fallback(); return }
                player.delegate = self
                if rate != 1 {
                    player.enableRate = true
                    player.rate = rate
                }
                self.activePlayer = player
                self.activeOwnVoice = true
                if !player.play() { self.stop() }
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in if activePlayer === player { stop() } }
    }

    func stop() {
        guard activeText != nil else { return }
        speechID = nil
        activePlayer?.stop()
        activePlayer = nil
        activeUtterance = nil
        activeText = nil
        activeLanguage = nil
        activeSlow = false
        activeOwnVoice = false
        synthesizer.stopSpeaking(at: .immediate)
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func stopAndRelease() async {
        stop()
        await withCheckedContinuation { continuation in
            audioQueue.async { continuation.resume() }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if activeUtterance === utterance { stop() } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in if activeUtterance === utterance { stop() } }
    }
}

struct SpeakButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var text: String
    var language: String = "en-US"
    /// Told of each tap that starts the reading.
    var onSpeak: (() -> Void)? = nil

    var body: some View {
        let playing = Speaker.shared.activeText == text && Speaker.shared.activeLanguage == language && !Speaker.shared.activeSlow
        Button {
            Speaker.shared.speak(text, language: language, preferences: model.settings.speech ?? SpeechPreferences())
            if !playing { onSpeak?() }
        } label: {
            // The waves ripple while the word is read; tapping again stops it.
            Image(systemName: playing ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                .font(.title3)
                .foregroundStyle(Palette.accentText)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.variableColor.iterative.dimInactiveLayers, options: .repeating, isActive: playing && !reduceMotion)
                .frame(width: 44, height: 44)
                .background(Palette.accent.opacity(playing ? 0.14 : 0), in: Circle())
                .animation(reduceMotion ? nil : Motion.pop, value: playing)
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(playing ? L.t("停止播放", "Stop audio") : L.pronounce)
        // UI tests read here which voice is playing.
        .accessibilityValue(AppRuntime.uiTesting && playing ? (Speaker.shared.activeOwnVoice ? "app voice" : "iPhone voice") : "")
    }
}

extension Color {
    init?(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard value.count == 6, let number = UInt32(value, radix: 16) else { return nil }
        self.init(
            red: Double((number >> 16) & 0xFF) / 255,
            green: Double((number >> 8) & 0xFF) / 255,
            blue: Double(number & 0xFF) / 255
        )
    }
}
