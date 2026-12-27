import Foundation

/// The translation of a text, from Translations/<language>.lproj/Localizable.strings. English texts are the keys.
/// SwiftUI looks up literal texts by itself: this is for AppKit and for texts held in variables.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let text = NSLocalizedString(key, comment: "")
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}
