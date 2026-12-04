import SwiftUI

// Display and accessibility choices, and Settings > Display & Accessibility.
//
// Each choice is one value in UserDefaults, named in Pref; list new ones in Pref.all so that "Reset to
// defaults" covers them. DisplayPreferences applies them at the top of the app and on sheets. A status
// is never shown by color alone: it always has words, and a shape on the dot unless switched off.

// Display and accessibility choices, saved on the device.
enum Pref {
    static let textSize = "textSize"
    static let fontStyle = "fontStyle"
    static let boldText = "boldText"
    static let accent = "accentColor"
    static let highContrast = "highContrast"
    static let statusSymbols = "statusSymbols"
    static let colorBlind = "colorBlindColors"
    static let reduceMotion = "reduceMotion"
    static let all = [textSize, fontStyle, boldText, accent, highContrast, statusSymbols, colorBlind, reduceMotion, Appearance.key]
}

enum TextSize: String, CaseIterable, Identifiable {
    case system, small, medium, large, extraLarge, huge, largest
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: String(localized: "Match iPhone")
        case .small: String(localized: "Small")
        case .medium: String(localized: "Medium")
        case .large: String(localized: "Large")
        case .extraLarge: String(localized: "Extra large")
        case .huge: String(localized: "Huge")
        case .largest: String(localized: "Largest")
        }
    }

    // "Match iPhone" allows the whole range, so the system setting applies.
    var range: ClosedRange<DynamicTypeSize> {
        let fixed: DynamicTypeSize
        switch self {
        case .system: return .xSmall ... .accessibility5
        case .small: fixed = .small
        case .medium: fixed = .large
        case .large: fixed = .xxLarge
        case .extraLarge: fixed = .accessibility1
        case .huge: fixed = .accessibility3
        case .largest: fixed = .accessibility5
        }
        return fixed ... fixed
    }
}

enum FontStyle: String, CaseIterable, Identifiable {
    case standard, rounded, serif, monospaced
    var id: String { rawValue }
    var label: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .rounded: String(localized: "Rounded")
        case .serif: String(localized: "Serif")
        case .monospaced: String(localized: "Monospaced")
        }
    }

    var design: Font.Design {
        switch self {
        case .standard: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case blue, purple, pink, orange, teal, yellow
    var id: String { rawValue }
    var label: String {
        switch self {
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .orange: String(localized: "Orange")
        case .teal: String(localized: "Teal")
        case .yellow: String(localized: "Yellow")
        }
    }

    var color: Color {
        switch self {
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .orange: .orange
        case .teal: .teal
        case .yellow: .yellow
        }
    }
}

// How a connection status looks: words, color and a shape, so color is never the only clue.
struct StatusStyle {
    let label: String
    let color: Color
    let symbol: String

    init(status: String, colorBlind: Bool) {
        // The color-blind set uses blue, yellow and vermilion, which stay distinct for most people.
        let good = colorBlind ? Color(red: 0.0, green: 0.45, blue: 0.9) : .green
        let bad = colorBlind ? Color(red: 0.84, green: 0.37, blue: 0.0) : .red
        switch status {
        case "working": (label, color, symbol) = (String(localized: "Working"), good, "arrow.triangle.2.circlepath")
        case "waiting": (label, color, symbol) = (String(localized: "Waiting"), .yellow, "pause.fill")
        case "error": (label, color, symbol) = (String(localized: "Error"), bad, "xmark")
        default: (label, color, symbol) = (String(localized: "OK"), good, "checkmark")
        }
    }
}

// Applies the saved choices to the whole app.
struct DisplayPreferences: ViewModifier {
    @AppStorage(Appearance.key) private var appearance = Appearance.dark
    @AppStorage(Pref.textSize) private var textSize = TextSize.system
    @AppStorage(Pref.fontStyle) private var fontStyle = FontStyle.standard
    @AppStorage(Pref.boldText) private var boldText = false
    @AppStorage(Pref.accent) private var accent = AccentChoice.blue

    func body(content: Content) -> some View {
        content
            .fontDesign(fontStyle.design)
            .fontWeight(boldText ? .semibold : nil)
            .dynamicTypeSize(textSize.range)
            .tint(accent.color)
            .preferredColorScheme(appearance.colorScheme)
    }
}

// Gray helper text, shown at full strength when high contrast is on.
private struct DetailText: ViewModifier {
    @AppStorage(Pref.highContrast) private var highContrast = false

    func body(content: Content) -> some View {
        content.foregroundStyle(highContrast ? Color.primary : Color.secondary)
    }
}

extension View {
    func detailText() -> some View { modifier(DetailText()) }
}

struct DisplaySettingsView: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.dark
    @AppStorage(Pref.textSize) private var textSize = TextSize.system
    @AppStorage(Pref.fontStyle) private var fontStyle = FontStyle.standard
    @AppStorage(Pref.boldText) private var boldText = false
    @AppStorage(Pref.accent) private var accent = AccentChoice.blue
    @AppStorage(Pref.highContrast) private var highContrast = false
    @AppStorage(Pref.statusSymbols) private var statusSymbols = true
    @AppStorage(Pref.colorBlind) private var colorBlind = false
    @AppStorage(Pref.reduceMotion) private var reduceMotion = false

    var body: some View {
        Form {
            ScreenTitle("Display")
            Section("Preview") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Build finished").font(.headline)
                    Text("The app built with no errors.")
                    Text("Today at 2:15 PM").font(.caption).detailText()
                }
                HStack {
                    ForEach(["ok", "waiting", "error"], id: \.self) { status in
                        let style = StatusStyle(status: status, colorBlind: colorBlind)
                        VStack {
                            StatusDot(style: style, showSymbol: statusSymbols)
                            Text(style.label).font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Section("Text") {
                Picker("Text size", selection: $textSize) {
                    ForEach(TextSize.allCases) { Text($0.label).tag($0) }
                }
                Picker("Font", selection: $fontStyle) {
                    ForEach(FontStyle.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Bold text", isOn: $boldText)
            }
            Section("Colors") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
                Picker("Accent color", selection: $accent) {
                    ForEach(AccentChoice.allCases) { Text($0.label).tag($0) }
                }
                Toggle("High contrast text", isOn: $highContrast)
            }
            Section {
                Toggle("Symbols on status dots", isOn: $statusSymbols)
                Toggle("Color-blind friendly colors", isOn: $colorBlind)
                Toggle("Reduce motion", isOn: $reduceMotion)
            } header: {
                Text("Vision and motion")
            } footer: {
                Text("Reduce motion is also on whenever it is on in your iPhone's settings.")
            }
            Button("Reset to defaults", role: .destructive) {
                Pref.all.forEach { UserDefaults.standard.removeObject(forKey: $0) }
            }
        }
        .centeredTitleScreen("Display")
    }
}
