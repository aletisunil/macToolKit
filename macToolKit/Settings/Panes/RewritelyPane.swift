import SwiftUI

struct RewritelyPane: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var rewritely = AppState.shared.rewritely
    @ObservedObject private var triggers = AppState.shared.rewritely.triggers
    @State private var editingTrigger: RewriteTrigger?

    var body: some View {
        HeroCard(tab: .rewritely) {
            StatusColumn(title: "Status", isOn: appState.rewritelyEnabled) {
                appState.rewritelyEnabled.toggle()
            }
        }

        if let reason = RewriteEngine.availabilityDescription() {
            Card {
                WarningRow(text: reason, icon: "exclamationmark.triangle.fill")
            }
        }
        TapStatusCard(featureName: "Rewritely",
                      isEnabled: appState.rewritelyEnabled,
                      tapActive: rewritely.tapActive)

        let unreachable = triggers.unreachable
        if !unreachable.isEmpty {
            Card {
                ForEach(unreachable) { trigger in
                    WarningRow(
                        text: "\(trigger.word) can never fire: another trigger fires first while you type it. Edit or remove one of them.",
                        icon: "exclamationmark.triangle.fill")
                }
            }
        }

        SectionHeader(title: "Triggers", actionTitle: "Add Trigger") {
            editingTrigger = RewriteTrigger(
                word: "",
                prompt: "Rewrite the following text.\n\n{{text}}")
        }

        Card {
            ForEach(triggers.triggers) { trigger in
                HStack(spacing: 14) {
                    ValueBadge(text: trigger.word)
                    Text(trigger.prompt.replacingOccurrences(of: "\n", with: " "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 12)
                    HStack(spacing: 6) {
                        Button("Edit") { editingTrigger = trigger }
                        Button("Remove", role: .destructive) {
                            triggers.triggers.removeAll { $0.id == trigger.id }
                        }
                    }
                }
                if trigger.id != triggers.triggers.last?.id {
                    RowDivider()
                }
            }
            if triggers.triggers.isEmpty {
                Text("No triggers yet. Add one, then type it at the end of any text field.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }

        Text("Use {{text}} in a prompt to mark where the field's text goes.")
            .font(.caption)
            .foregroundStyle(.tertiary)

        Color.clear.frame(height: 0)
            .sheet(item: $editingTrigger) { trigger in
                TriggerEditorSheet(
                    trigger: trigger,
                    problem: { word in triggers.problem(with: word, id: trigger.id) },
                    onSave: { updated in
                        if let index = triggers.triggers.firstIndex(where: { $0.id == updated.id }) {
                            triggers.triggers[index] = updated
                        } else {
                            triggers.triggers.append(updated)
                        }
                    })
            }
    }
}

// MARK: - Editor sheets

/// Edits a trigger in local state and commits on Save.
struct TriggerEditorSheet: View {
    @State private var word: String
    @State private var prompt: String
    private let id: UUID
    private let isNew: Bool
    private let problem: (String) -> String?
    private let onSave: (RewriteTrigger) -> Void
    @Environment(\.dismiss) private var dismiss

    init(trigger: RewriteTrigger, problem: @escaping (String) -> String?,
         onSave: @escaping (RewriteTrigger) -> Void) {
        _word = State(initialValue: trigger.word)
        _prompt = State(initialValue: trigger.prompt)
        id = trigger.id
        isNew = trigger.word.isEmpty
        self.problem = problem
        self.onSave = onSave
    }

    private var trimmedWord: String {
        word.trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        let wordProblem = problem(trimmedWord)
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "New Trigger" : "Edit Trigger")
                .font(.headline)
            TextField("Trigger word", text: $word, prompt: Text(";;name"))
                .font(.body.monospaced())
                .textFieldStyle(.roundedBorder)
            // An empty field needs no message: Save is simply not available yet.
            if let wordProblem, !trimmedWord.isEmpty {
                WarningRow(text: wordProblem, icon: "exclamationmark.triangle.fill")
            } else if TriggerStore.isPlainWord(trimmedWord) {
                WarningRow(
                    text: "Words of letters only also fire at the end of ordinary words. Start it with a symbol, such as ;;\(trimmedWord).",
                    icon: "lightbulb")
            }
            Text("Prompt - {{text}} marks where the field's text goes.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $prompt)
                .font(.body)
                .frame(minHeight: 110)
                .padding(4)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color(nsColor: .separatorColor))
                )
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard problem(trimmedWord) == nil else { return }
                    onSave(RewriteTrigger(id: id, word: trimmedWord, prompt: prompt))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(wordProblem != nil)
            }
        }
        .padding(16)
        .frame(width: 420)
    }
}
