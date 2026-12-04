import Foundation

// SI Notify speaks English and Simplified Chinese. The words are in Localizable.xcstrings, and iOS
// picks the language from the device, or from Settings > SI Notify > Language.
//
// Text written straight into a view is translated by itself. Words made in code use String(localized:).
// What other people wrote (message titles, text and sender names) is always shown as it was sent.

// Puts finished sentences together. English separates them with a space; Chinese uses none.
func joinSentences(_ sentences: [String], language: String? = Bundle.main.preferredLocalizations.first) -> String {
    sentences.joined(separator: language?.hasPrefix("zh") == true ? "" : " ")
}
