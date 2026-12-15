import Foundation
import Combine

struct RewriteTrigger: Codable, Identifiable, Equatable {
    var id: UUID
    /// Typed at the end of a text field to fire the rewrite, e.g. ";;fix".
    var word: String
    /// Prompt sent to the model; "{{text}}" is replaced with the field text.
    var prompt: String

    init(id: UUID = UUID(), word: String, prompt: String) {
        self.id = id
        self.word = word
        self.prompt = prompt
    }
}

@MainActor
final class TriggerStore: ObservableObject {
    @Published var triggers: [RewriteTrigger] {
        didSet { save() }
    }

    private static let key = "rewriteTriggers"

    static let defaultTriggers: [RewriteTrigger] = [
        RewriteTrigger(word: ";;fix",
                       prompt: "Fix all spelling, typo and grammar mistakes in the following text. Keep the wording, tone and meaning unchanged. Output only the corrected text.\n\n{{text}}"),
        RewriteTrigger(word: ";;tight",
                       prompt: "Rewrite the following text to be concise and clear. Preserve the meaning and tone. Output only the rewritten text.\n\n{{text}}"),
        RewriteTrigger(word: ";;prof",
                       prompt: "Rewrite the following text in a polite, professional tone. Output only the rewritten text.\n\n{{text}}"),
    ]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([RewriteTrigger].self, from: data) {
            triggers = saved
        } else {
            triggers = Self.defaultTriggers
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(triggers) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    /// The longest trigger the buffer ends with. A short word can be the end
    /// of a longer one (";;fix" and "x;;fix"), and the longer one is the one
    /// that was typed.
    func match(suffixOf buffer: String) -> RewriteTrigger? {
        triggers
            .filter { !$0.word.isEmpty && buffer.hasSuffix($0.word) }
            .max { $0.word.count < $1.word.count }
    }

    // MARK: Validation

    /// Why `word` can't be saved as the trigger with this `id`, or nil.
    func problem(with word: String, id: UUID) -> String? {
        if word.isEmpty { return "Enter a trigger word." }
        if word.contains(where: \.isWhitespace) { return "A trigger word can't contain spaces." }
        for other in triggers where other.id != id {
            if other.word == word {
                return "\(word) is already a trigger."
            }
            if Self.firesInside(other.word, word) {
                return "\(other.word) would fire before \(word) is fully typed."
            }
            if Self.firesInside(word, other.word) {
                return "\(other.word) could never fire: \(word) fires while you type it."
            }
        }
        return nil
    }

    /// Whether typing `long` fires `short` on the way: `short` ends somewhere
    /// inside `long`, before its last character. The buffer is checked after
    /// every key, so `long` is then never reached.
    static func firesInside(_ short: String, _ long: String) -> Bool {
        !short.isEmpty && short.count < long.count && long.dropLast().contains(short)
    }

    /// A word of letters only also ends ordinary words ("fix" ends "prefix").
    static func isPlainWord(_ word: String) -> Bool {
        !word.isEmpty && word.allSatisfy(\.isLetter)
    }

    /// Saved triggers that can never fire, from before the editor checked
    /// for conflicts: another trigger fires while they are typed, or an
    /// earlier one has the same word.
    var unreachable: [RewriteTrigger] {
        triggers.enumerated().compactMap { index, trigger in
            let blocked = triggers.enumerated().contains { otherIndex, other in
                otherIndex != index
                    && (Self.firesInside(other.word, trigger.word)
                        || (other.word == trigger.word && otherIndex < index))
            }
            return blocked ? trigger : nil
        }
    }
}
