import SwiftUI

// MARK: - Text that arrives as a String
//
// SwiftUI shows a `String` variable verbatim (`Text(title)`), while a literal (`Text("Done")`)
// is looked up in `Localizable.xcstrings`. These overloads look the variable up too, in the app's
// language (`AppLocalization`), so titles passed to components and names returned by enums are
// translated as well. They are disfavoured, like SwiftUI's own `StringProtocol` versions, so a
// literal still goes to SwiftUI's `LocalizedStringKey` initialiser (keeping its "%lld" keys), and
// being concrete they win over SwiftUI's generic versions for a `String`.
// Text with no entry in the table (a food someone typed) shows as it is.

extension Text {
    @_disfavoredOverload
    init(_ content: String) {
        self.init(verbatim: AppLocalization.translate(content))
    }
}

extension Label where Title == Text, Icon == Image {
    @_disfavoredOverload
    init(_ title: String, systemImage name: String) {
        self.init { Text(verbatim: AppLocalization.translate(title)) } icon: { Image(systemName: name) }
    }
}

extension Button where Label == Text {
    @_disfavoredOverload
    init(_ title: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { Text(verbatim: AppLocalization.translate(title)) }
    }

    @_disfavoredOverload
    init(_ title: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(verbatim: AppLocalization.translate(title)) }
    }
}

extension Toggle where Label == Text {
    @_disfavoredOverload
    init(_ title: String, isOn: Binding<Bool>) {
        self.init(isOn: isOn) { Text(verbatim: AppLocalization.translate(title)) }
    }
}

extension Section where Parent == Text, Content: View, Footer == EmptyView {
    @_disfavoredOverload
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(verbatim: AppLocalization.translate(title)) })
    }
}

extension View {
    @_disfavoredOverload
    func navigationTitle(_ title: String) -> some View {
        navigationTitle(Text(verbatim: AppLocalization.translate(title)))
    }

    // VoiceOver's words too: a label, hint or value passed as a `String` (an option's title, a
    // pill's hint) was read in English in every language, though the same words show translated.
    @_disfavoredOverload
    func accessibilityLabel(_ label: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityLabel(Text(verbatim: AppLocalization.translate(label)))
    }

    @_disfavoredOverload
    func accessibilityHint(_ hint: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityHint(Text(verbatim: AppLocalization.translate(hint)))
    }

    @_disfavoredOverload
    func accessibilityValue(_ value: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(Text(verbatim: AppLocalization.translate(value)))
    }
}
