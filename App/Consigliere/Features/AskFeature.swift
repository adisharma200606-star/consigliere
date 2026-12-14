import AppKit
import ConsigliereCore

/// Ask: anything that reads like a question goes to Ollama or Anthropic (the person's own key), and the short answer shows in the notch.
/// The only feature that needs the internet to work at all.
@MainActor
final class AskFeature {
    private let stage: Stage
    private var model: NotchModel { stage.model }
    private var askTask: Task<Void, Never>?

    init(stage: Stage) {
        self.stage = stage
        // Closing the notch drops a question still on its way.
        stage.onClose { [weak self] in
            self?.askTask?.cancel()
            self?.askTask = nil
        }
    }

    func ask(_ question: String) {
        stage.cancelAutoClose()
        askTask?.cancel()
        model.question = question
        model.answerText = ""
        model.answerCommand = nil
        model.didCopy = false
        model.isThinking = true
        model.screen = .answer
        if !stage.controller.isOpen { stage.controller.open(takeKeyboard: true) }

        // The clipboard is only read, and only sent, when the question points at it ("explain this").
        let clip = Ask.wantsClipboard(question) ? NSPasteboard.general.string(forType: .string) : nil
        let settings = stage.config.ask

        askTask = Task { @MainActor [weak self] in
            let text: String
            var command: String? = nil
            do {
                let answer = try await AskClient.ask(question: question, clip: clip, config: settings)
                text = answer.text
                command = answer.command
            } catch {
                text = AskClient.explain(error)
            }
            guard let self = self, !Task.isCancelled, self.model.screen == .answer else { return }
            self.model.isThinking = false
            self.model.answerText = text
            self.model.answerCommand = command
            self.stage.sounds.play(.answer)
            self.stage.speak("explained")
        }
    }

    /// The copy button under an answer that came with a command.
    func copyCommand() {
        guard let command = model.answerCommand else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        model.didCopy = true
    }
}
