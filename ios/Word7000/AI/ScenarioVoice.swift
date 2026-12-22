import Foundation
import Word7000Core

/// WordCat Next: the scenario conversations, recorded. Every line of every
/// stage, in both languages, was voiced ahead of time (ElevenLabs v4, a voice
/// for each role and one for the learner's side) and ships in the app, so the
/// listening step and the model replies sound like people talking rather than
/// the iPhone's reader. Speaker plays a recording whenever the text it is
/// asked to read is one of these lines, and reads anything else as before.
enum ScenarioVoice {
    /// "en|Just two, thanks." → "restaurant-0-0-reply-en".
    private static let index: [String: String] = {
        var index: [String: String] = [:]
        for scenario in SpeakingScenarios.all {
            for (stageIndex, stage) in scenario.stages.enumerated() {
                for (turnIndex, turn) in stage.turns.enumerated() {
                    for language in ["zh", "en"] {
                        for (kind, line) in [("partner", turn.partner), ("reply", turn.reply)] {
                            let text = language == "zh" ? line.zh : line.en
                            let name = "\(scenario.id)-\(stageIndex)-\(turnIndex)-\(kind)-\(language)"
                            index[key(text, language: language)] = name
                            // The repeat step says only the reply's first sentence (or
                            // two) when it is long; that part has a recording of its own.
                            if kind == "reply" {
                                let said = ShadowingCheck.sentence(from: text, chinese: language == "zh")
                                if said != text.trimmingCharacters(in: .whitespacesAndNewlines) {
                                    index[key(said, language: language)] = name + "-shadow"
                                }
                            }
                        }
                    }
                }
            }
        }
        return index
    }()

    private static func key(_ text: String, language: String) -> String {
        "\(language.prefix(2))|\(text.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    static func clip(for text: String, language: String) -> Data? {
        url(for: text, language: language).flatMap { try? Data(contentsOf: $0) }
    }

    /// The recording of `text` in `language` ("en-US", "zh-TW"), if there is one.
    static func url(for text: String, language: String) -> URL? {
        guard let name = index[key(text, language: language)] else { return nil }
        return Bundle.main.url(forResource: name, withExtension: "mp3")
            ?? Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: "ScenarioAudio")
    }
}
