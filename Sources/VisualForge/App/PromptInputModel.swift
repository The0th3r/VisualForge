import Combine

@MainActor
final class PromptInputModel: ObservableObject {
    @Published var text: String

    init(text: String = "") {
        self.text = text
    }
}
