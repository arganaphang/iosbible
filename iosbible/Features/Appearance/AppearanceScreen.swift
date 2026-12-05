import SwiftUI

/// Theme, font, text size and line spacing, with a live preview.
struct AppearanceScreen: View {
    @Environment(\.dismiss) private var dismiss
    let store: Store<AppearanceFeature>

    private var settings: ReaderSettings { store.state.settings }
    private var style: ReaderStyle { ReaderStyle(settings) }
    private var theme: ReaderTheme { settings.theme }
    private var textSize: Double { settings.textSize }
    private var lineSpacing: Double { settings.lineSpacing }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview
                        .listRowInsets(EdgeInsets())
                }

                Section("Theme") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(ReaderTheme.allCases) { option in
                                ThemeSwatch(theme: option, isSelected: option == theme) { store.send(.setTheme(option)) }
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }

                Section("Font") {
                    Picker("Font", selection: store.binding({ $0.settings.font }, send: AppearanceIntent.setFont)) {
                        ForEach(ReaderFont.allCases) { option in
                            Text(option.name)
                                .font(option.font(size: 17))
                                .tag(option)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }

                Section {
                    LabeledContent("Text Size") {
                        Text("\(Int(textSize)) pt").monospacedDigit().foregroundStyle(.secondary)
                    }
                    HStack {
                        Image(systemName: "textformat.size.smaller").accessibilityHidden(true)
                        Slider(value: store.binding({ $0.settings.textSize }, send: AppearanceIntent.setTextSize), in: ReaderSettings.textSizeRange, step: 1)
                            .accessibilityLabel("Text size")
                        Image(systemName: "textformat.size.larger").accessibilityHidden(true)
                    }
                } footer: {
                    Text("You can also pinch the text while reading.")
                }

                Section("Line Spacing") {
                    Picker("Line Spacing", selection: store.binding({ $0.settings.lineSpacing }, send: AppearanceIntent.setLineSpacing)) {
                        Text("Compact").tag(0.1)
                        Text("Normal").tag(0.35)
                        Text("Relaxed").tag(0.6)
                        Text("Loose").tag(0.9)
                    }
                    .pickerStyle(.segmented)
                    Slider(value: store.binding({ $0.settings.lineSpacing }, send: AppearanceIntent.setLineSpacing), in: ReaderSettings.lineSpacingRange, step: 0.05)
                        .accessibilityLabel("Line spacing")
                        .accessibilityValue("\(Int((1 + lineSpacing) * 100)) percent")
                }
            }
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The Creation")
                .font(style.bodyFont(scale: 0.95, weight: .bold))
                .frame(maxWidth: .infinity)
            Text(previewVerse)
                .font(style.bodyFont())
                .lineSpacing(style.lineGap)
        }
        .foregroundStyle(style.theme.text)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(style.theme.background)
        .environment(\.colorScheme, style.theme.colorScheme ?? .light)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preview")
    }

    /// Sample text in the app’s language: Genesis 1:1 with a red-letter phrase from John 8:12.
    private var previewVerse: AttributedString {
        var n = AttributedString("1\u{2009}")
        n.font = .system(size: textSize * 0.6, weight: .semibold)
        n.baselineOffset = textSize * 0.35
        n.foregroundColor = style.theme.secondaryText
        var red = AttributedString(localized: "I am the light of the world; ")
        red.foregroundColor = style.theme.redLetter
        return n + AttributedString(localized: "In the beginning God created the heavens and the earth. ") + red
            + AttributedString(localized: "whoever follows me will never walk in darkness.")
    }
}

private struct ThemeSwatch: View {
    let theme: ReaderTheme
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                ZStack {
                    if theme == .system {
                        HStack(spacing: 0) {
                            Rectangle().fill(.white)
                            Rectangle().fill(.black)
                        }
                    } else {
                        Rectangle().fill(theme.background)
                    }
                    Text("Aa")
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .foregroundStyle(theme == .system ? .gray : theme.text)
                }
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isSelected ? Color.accentColor : .secondary.opacity(0.3), lineWidth: isSelected ? 3 : 1)
                }
                Text(theme.name)
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(theme.name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
