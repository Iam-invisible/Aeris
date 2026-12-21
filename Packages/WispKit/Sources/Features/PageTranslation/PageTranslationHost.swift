import SwiftUI
import Translation

/// On macOS 15 a `TranslationSession` can only come from SwiftUI's `.translationTask`, and macOS shows the
/// language download prompt from there too. Place one of these (it's invisible and zero-size) in each
/// browser window; whenever the model asks for a session, this hands it one and runs the translation.
public struct PageTranslationHost: View {
    private let model: PageTranslationModel

    public init(model: PageTranslationModel) {
        self.model = model
    }

    public var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .translationTask(model.configuration) { session in
                await model.run(with: session)
            }
    }
}
