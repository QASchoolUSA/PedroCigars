import SwiftUI
import UIKit

/// Named springs and Reduce Motion helpers for premium, gated motion.
enum HumidorMotion {
    static let appear = Animation.spring(duration: 0.48, bounce: 0.12)
    static let press = Animation.spring(duration: 0.28, bounce: 0.18)
    static let page = Animation.spring(duration: 0.42, bounce: 0.08)
    static let bar = Animation.spring(duration: 0.70, bounce: 0.10)
    static let stagger = Animation.spring(duration: 0.52, bounce: 0.08)

    static func appear(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : appear
    }

    static func press(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : press
    }

    static func page(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : page
    }

    static func bar(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : bar
    }

    /// Stagger delay for list row appear (seconds).
    static func staggerDelay(index: Int, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : min(Double(index) * 0.045, 0.28)
    }
}

extension View {
    /// Soft ambient depth for heroes / tour — keep hairline cards elsewhere.
    func humidorHeroDepth(radius: CGFloat = HumidorTheme.panelRadius) -> some View {
        // `radius` reserved for future continuous-corner clipping; depth uses fixed soft shadows.
        _ = radius
        return shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 8)
            .shadow(color: HumidorTheme.brass.opacity(0.04), radius: 1, x: 0, y: 0)
    }

    func humidorStaggerAppear(index: Int, appear: Bool, reduceMotion: Bool) -> some View {
        opacity(appear ? 1 : 0)
            .offset(y: appear || reduceMotion ? 0 : 10)
            .animation(
                HumidorMotion.stagger.delay(HumidorMotion.staggerDelay(index: index, reduceMotion: reduceMotion)),
                value: appear
            )
    }
}

/// Press feedback: spring scale + opacity, respects Reduce Motion.
struct HumidorPressStyle: ButtonStyle {
    var scale: CGFloat = 0.98
    var pressedOpacity: Double = 0.88

    func makeBody(configuration: Configuration) -> some View {
        HumidorPressBody(configuration: configuration, scale: scale, pressedOpacity: pressedOpacity)
    }
}

private struct HumidorPressBody: View {
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat
    let pressedOpacity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .animation(HumidorMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Prefer SwiftUI sensoryFeedback at call sites; these remain for imperative actions (toolbar, async).
enum HumidorHaptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
