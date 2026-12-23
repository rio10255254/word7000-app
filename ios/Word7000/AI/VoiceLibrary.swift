import Foundation
import Word7000Core

/// The app's own voices: words, open questions and their sample answers ship
/// voiced (ElevenLabs), example sentences are fetched when their card comes
/// up and kept. Speaker plays them wherever it is asked to read one of these
/// lines, and the iPhone reads whatever is not here: a learner's own words,
/// what the AI writes, or an example not fetched yet while offline.
@MainActor
final class VoiceLibrary {
    static let shared = VoiceLibrary()

    /// One file each, so a mode loads only what it plays.
    private static let packNames = ["voice-words-en", "voice-words-zh", "voice-talk-en", "voice-talk-zh"]
    private static let host = URL(string: "https://word7000-app.rio10255254.workers.dev/voice/")!

    private let packs: [VoicePack]
    /// Which example sentences have a voice to fetch: keys only.
    private let examples: VoicePack?
    private let folder: URL
    private var fetching: [UInt64: Task<Data?, Never>] = [:]

    private init() {
        packs = Self.packNames.compactMap { name in
            Bundle.main.url(forResource: name, withExtension: "bin").flatMap { VoicePack(url: $0) }
        }
        examples = Bundle.main.url(forResource: "voice-examples", withExtension: "bin").flatMap { VoicePack(url: $0) }
        voicesWords = examples != nil && Bundle.main.url(forResource: "voice-words-en", withExtension: "bin") != nil
        // Caches: iOS may clear it when the iPhone is short of room; the
        // clips then come again when next needed.
        folder = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("voice", isDirectory: true)
    }

    /// Whether words and their examples are voiced too, or only what is said in Speaking.
    let voicesWords: Bool

    /// Whether this line has a voice of its own, on the phone or to fetch.
    func covers(_ text: String, language: String) -> Bool {
        let key = VoicePack.key(text, language: language)
        return packs.contains { $0.contains(key) } || examples?.contains(key) == true
    }

    /// The line's clip if it is on the phone already.
    func clip(for text: String, language: String) -> Data? {
        let key = VoicePack.key(text, language: language)
        for pack in packs { if let clip = pack.clip(key) { return clip } }
        guard examples?.contains(key) == true else { return nil }
        return try? Data(contentsOf: file(key))
    }

    /// An example sentence's clip is on the server, not on the phone yet.
    func canFetch(_ text: String, language: String) -> Bool {
        !AppRuntime.uiTesting && examples?.contains(VoicePack.key(text, language: language)) == true
    }

    /// Fetches an example's clip ahead of its key being tapped.
    func prepare(_ text: String, language: String) {
        guard canFetch(text, language: language), !FileManager.default.fileExists(atPath: file(VoicePack.key(text, language: language)).path) else { return }
        _ = task(VoicePack.key(text, language: language))
    }

    /// The clip, waiting at most `seconds` for it: then the iPhone reads the
    /// line instead, and the clip is kept for next time.
    func fetch(_ text: String, language: String, within seconds: Double) async -> Data? {
        guard canFetch(text, language: language) else { return nil }
        let request = task(VoicePack.key(text, language: language))
        return await withCheckedContinuation { continuation in
            let once = Once(continuation)
            Task { once.finish(await request.value) }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                once.finish(nil)
            }
        }
    }

    /// Whichever of the two comes first answers; the other is ignored.
    @MainActor
    private final class Once {
        private var continuation: CheckedContinuation<Data?, Never>?
        init(_ continuation: CheckedContinuation<Data?, Never>) { self.continuation = continuation }
        func finish(_ data: Data?) {
            continuation?.resume(returning: data)
            continuation = nil
        }
    }

    private func file(_ key: UInt64) -> URL { folder.appendingPathComponent(VoicePack.fileName(key) + ".caf") }

    private func task(_ key: UInt64) -> Task<Data?, Never> {
        if let running = fetching[key] { return running }
        let url = Self.host.appendingPathComponent(VoicePack.fileName(key) + ".caf")
        let file = file(key), folder = folder
        let request = Task<Data?, Never> {
            defer { fetching[key] = nil }
            guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15)),
                  (response as? HTTPURLResponse)?.statusCode == 200, data.prefix(4) == Data("caff".utf8) else { return nil }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return data
        }
        fetching[key] = request
        return request
    }
}
