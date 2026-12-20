import SwiftUI

struct PortfolioHero: View {
    let title: String
    let valueCents: Int
    let stickCount: Int
    let subtitle: String
    var smokedCount: Int = 0
    var elevated: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.muted)

            VStack(alignment: .leading, spacing: 10) {
                Text(MoneyFormat.dollars(valueCents))
                    .font(HumidorFont.display(.largeTitle, weight: .regular))
                    .foregroundStyle(HumidorTheme.ash)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                // Signature brass plaque — the one bright moment on quiet chrome.
                Rectangle()
                    .fill(HumidorTheme.brass)
                    .frame(width: HumidorTheme.brassRuleWidth, height: HumidorTheme.brassRuleHeight)
                    .clipShape(Capsule())
                    .accessibilityHidden(true)
            }

            HStack(spacing: 12) {
                Text(onHandLabel)
                if smokedCount > 0 {
                    Text(smokedCount == 1 ? "1 smoked" : "\(smokedCount) smoked")
                }
                Text(subtitle)
            }
            .font(HumidorFont.body(.subheadline))
            .foregroundStyle(HumidorTheme.mist)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(HumidorTheme.cardPadding)
        .background {
            ZStack {
                HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true)
                if elevated {
                    RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    HumidorTheme.smoke.opacity(0.28),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            }
        }
        .humidorHeroDepth()
        .accessibilityElement(children: .combine)
    }

    private var onHandLabel: String {
        if smokedCount > 0 {
            return stickCount == 1 ? "1 on hand" : "\(stickCount) on hand"
        }
        return stickCount == 1 ? "1 pc" : "\(stickCount) pcs"
    }
}

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.muted)
                .textCase(nil)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            if let actionTitle, let action {
                Button {
                    HumidorHaptics.light()
                    action()
                } label: {
                    Text(actionTitle)
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.brass)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    var systemImage: String? = nil
    var glyph: ScreenGlyph.Kind? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    init(
        title: String,
        message: String,
        systemImage: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.glyph = nil
        self.actionTitle = actionTitle
        self.action = action
    }

    init(
        title: String,
        message: String,
        glyph: ScreenGlyph.Kind,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = nil
        self.glyph = glyph
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: 16) {
            if let glyph {
                ScreenGlyph(kind: glyph, size: 44)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(HumidorTheme.muted)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 8) {
                Text(title)
                    .font(HumidorFont.display(.title3, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(HumidorTheme.mist)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(BrassButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
    }
}

/// Compact quantity control: − / editable field / +.
struct QuantityEditor: View {
    @Binding var value: Int
    var range: ClosedRange<Int> = 1...100
    var accessibilityLabel: String = "Quantity"

    @State private var draft: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            stepButton(systemName: "minus", enabled: value > range.lowerBound) {
                value = max(range.lowerBound, value - 1)
                syncDraft()
            }

            TextField("", text: $draft)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(HumidorFont.mono(.body, weight: .medium))
                .foregroundStyle(HumidorTheme.ash)
                .monospacedDigit()
                .focused($focused)
                .frame(minWidth: 36, minHeight: 36)
                .padding(.horizontal, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(HumidorTheme.smoke)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(focused ? HumidorTheme.brass.opacity(0.55) : HumidorTheme.hairline, lineWidth: 1)
                )
                .onChange(of: draft) { _, text in
                    applyDraft(text)
                }
                .onChange(of: value) { _, _ in
                    if !focused { syncDraft() }
                }
                .onChange(of: focused) { _, isFocused in
                    if !isFocused { commitDraft() }
                }
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") {
                            commitDraft()
                            focused = false
                        }
                        .foregroundStyle(HumidorTheme.brass)
                    }
                }

            stepButton(systemName: "plus", enabled: value < range.upperBound) {
                value = min(range.upperBound, value + 1)
                syncDraft()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(value)")
        .onAppear { syncDraft() }
    }

    private func stepButton(systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? HumidorTheme.ash : HumidorTheme.muted.opacity(0.5))
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(HumidorTheme.smoke)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(HumidorTheme.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(systemName == "plus" ? "Increase" : "Decrease")
    }

    private func syncDraft() {
        draft = "\(value)"
    }

    private func applyDraft(_ text: String) {
        let digits = text.filter(\.isNumber)
        if digits != text {
            draft = digits
            return
        }
        guard !digits.isEmpty, let parsed = Int(digits) else { return }
        value = min(max(parsed, range.lowerBound), range.upperBound)
    }

    private func commitDraft() {
        if let parsed = Int(draft.filter(\.isNumber)) {
            value = min(max(parsed, range.lowerBound), range.upperBound)
        }
        syncDraft()
    }
}

/// Primary action — brass fill, dark ink text, spring press.
struct BrassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BrassButtonBody(configuration: configuration)
    }
}

private struct BrassButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(HumidorFont.body(.body, weight: .medium))
            .foregroundStyle(HumidorTheme.ink.opacity(isEnabled ? 1 : 0.45))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                    .fill(HumidorTheme.brass.opacity(backgroundOpacity))
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(HumidorMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }

    private var backgroundOpacity: Double {
        if !isEnabled { return 0.45 }
        return configuration.isPressed ? 0.82 : 1
    }
}

/// Secondary — raised surface + hairline, spring press.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration)
    }
}

private struct SecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .font(HumidorFont.body(.subheadline, weight: .medium))
            .foregroundStyle(HumidorTheme.ash)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                    .fill(HumidorTheme.smoke.opacity(configuration.isPressed ? 0.7 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                    .stroke(HumidorTheme.hairline, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(HumidorMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Quiet confidence label — mono text, not a glowing pill.
struct ConfidenceBadge: View {
    let confidence: Double

    var body: some View {
        Text(ConfidenceLabel.text(for: confidence))
            .font(HumidorFont.mono(.caption2))
            .foregroundStyle(HumidorTheme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(HumidorTheme.smoke)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(HumidorTheme.hairline, lineWidth: 1)
                    )
            )
    }
}

/// Field chrome shared by forms and Add flow.
struct HumidorFieldBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
            .fill(HumidorTheme.smoke)
            .overlay(
                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                    .stroke(HumidorTheme.hairline, lineWidth: 1)
            )
    }
}

struct HumidorFieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(HumidorFieldBackground())
            .foregroundStyle(HumidorTheme.ash)
    }
}

extension View {
    func humidorField() -> some View {
        modifier(HumidorFieldModifier())
    }
}

/// Custom segmented control matching quiet graphite + brass selection.
struct HumidorSegmentedControl<Selection: Hashable>: View {
    let options: [(Selection, String)]
    @Binding var selection: Selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, title in
                let selected = selection == value
                Button {
                    withAnimation(HumidorMotion.page(reduceMotion: reduceMotion)) {
                        selection = value
                    }
                } label: {
                    Text(title)
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(selected ? HumidorTheme.ink : HumidorTheme.mist)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .frame(minHeight: 44)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius - 4, style: .continuous)
                                    .fill(HumidorTheme.brass)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                .fill(HumidorTheme.smoke)
                .overlay(
                    RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                        .stroke(HumidorTheme.hairline, lineWidth: 1)
                )
        )
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}
