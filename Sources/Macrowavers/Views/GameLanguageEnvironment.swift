import SwiftUI

extension View {
    /// Tells this view's words in the language the player chose in Settings (`GameSettings.textLanguage`), laid out
    /// that language's way round; nil leaves the headset's language as it is.
    ///
    /// `Text("…")` reads the string catalog in its environment's locale, so this is all a view of literals needs;
    /// text held by the model is looked up with `Locale.words`, from the same environment.
    /// On the root of each window, and inside each RealityView attachment like the view models, so the words never
    /// depend on what an attachment inherits.
    func gameLanguage(_ language: GameLanguage?) -> some View {
        // The environment is changed in place, never the view around it: choosing a language must not rebuild the
        // window the choice is made in.
        transformEnvironment(\.locale) { locale in
            if let language { locale = language.locale }
        }
        .transformEnvironment(\.layoutDirection) { direction in
            if let language { direction = language.isRightToLeft ? .rightToLeft : .leftToRight }
        }
    }
}
