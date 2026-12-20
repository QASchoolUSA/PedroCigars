import SwiftUI

extension View {
    /// Consistent Dynamic Type + VoiceOver labels for monetary figures.
    func accessibilityMoney(_ cents: Int, label: String) -> some View {
        accessibilityLabel("\(label), \(MoneyFormat.dollars(cents))")
    }

    func reduceMotionAwareScale(_ active: Bool) -> some View {
        modifier(ReduceMotionAwareScale(active: active))
    }
}

struct ReduceMotionAwareScale: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(active || reduceMotion ? 1 : 0.98)
            .animation(HumidorMotion.press(reduceMotion: reduceMotion), value: active)
    }
}
