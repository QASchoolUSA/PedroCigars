import SwiftUI

/// Humidor design tokens — quiet cedar drawer, brass plaque, low lamp light.
/// Surfaces stay warm graphite; brass appears only on the primary action and key figures.
public enum HumidorTheme {
    // Warm graphite ramp (app chrome)
    public static let ink = Color(hex: 0x12110F)          // deepest / page
    public static let walnut = Color(hex: 0x1C1A18)       // card
    public static let smoke = Color(hex: 0x262421)        // raised / input
    public static let ash = Color(hex: 0xEFE9DE)          // primary text
    public static let mist = Color(hex: 0xAAA398)         // secondary text
    /// Meta / icons — lifted for AA on smoke (~4.6:1).
    public static let muted = Color(hex: 0x9A948A)

    // Accent + semantic (use sparingly)
    public static let brass = Color(hex: 0xC4A574)
    public static let cedar = Color(hex: 0x8B5E3C)        // moments only (climate / wood mark)
    /// In-range — lifted for AA on smoke.
    public static let success = Color(hex: 0x7FA085)
    /// Off-target — distinct from brass, AA on smoke.
    public static let warning = Color(hex: 0xD4A574)
    /// Destructive — AA body on walnut/smoke.
    public static let danger = Color(hex: 0xE07A55)

    /// Quiet hairline: primary text at ~10% opacity (was 8%; slightly more visible).
    public static let hairline = ash.opacity(0.10)

    /// 4pt grid — page / section / group / row rhythm.
    public static let pagePadding: CGFloat = 24
    public static let sectionGap: CGFloat = 32
    public static let groupGap: CGFloat = 16
    public static let rowGap: CGFloat = 8
    public static let cardPadding: CGFloat = 20
    public static let controlRadius: CGFloat = 12
    public static let cardRadius: CGFloat = 16
    public static let panelRadius: CGFloat = 20

    /// Signature brass plaque under hero figures.
    public static let brassRuleWidth: CGFloat = 36
    public static let brassRuleHeight: CGFloat = 2
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

public enum HumidorFont {
    /// Display serif — prefer text-style variants for Dynamic Type.
    public static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// Dynamic Type–aware serif display.
    public static func display(_ style: Font.TextStyle, weight: Font.Weight = .medium) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    public static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func body(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .default, weight: weight)
    }

    public static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    public static func mono(_ style: Font.TextStyle, weight: Font.Weight = .medium) -> Font {
        .system(style, design: .monospaced, weight: weight)
    }
}

public struct HumidorBackground: View {
    public var atmospheric: Bool = false

    public init(atmospheric: Bool = false) {
        self.atmospheric = atmospheric
    }

    public var body: some View {
        ZStack {
            HumidorTheme.ink
            if atmospheric {
                LinearGradient(
                    colors: [
                        HumidorTheme.walnut.opacity(0.55),
                        HumidorTheme.ink,
                        HumidorTheme.ink
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
    }
}

/// Shared surface for cards and list rows — quiet fill + hairline, no glow.
public struct HumidorCardBackground: View {
    var radius: CGFloat = HumidorTheme.cardRadius
    var raised: Bool = false
    /// Soft material wash on top of graphite (modern HIG depth without abandoning brand).
    var material: Bool = false

    public init(radius: CGFloat = HumidorTheme.cardRadius, raised: Bool = false, material: Bool = false) {
        self.radius = radius
        self.raised = raised
        self.material = material
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(raised ? HumidorTheme.smoke : HumidorTheme.walnut)
            .overlay {
                if material {
                    materialWash
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(HumidorTheme.hairline, lineWidth: 1)
            )
    }

    @ViewBuilder
    private var materialWash: some View {
        if #available(iOS 26.0, *) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.clear)
                .glassEffect(.regular.tint(HumidorTheme.walnut.opacity(0.35)), in: .rect(cornerRadius: radius))
        } else {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(0.22)
        }
    }
}

// MARK: - Bar / sheet chrome (Liquid Glass when available, materials otherwise)

public enum HumidorChrome {
    /// Applies translucent bar treatment: glass on newest OS, material fallback, solid ink last resort.
    @ViewBuilder
    public static func tabBarBackground<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .toolbarBackground(.ultraThinMaterial, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarColorScheme(.dark, for: .tabBar)
    }
}

public extension View {
    /// Navigation / tab bar chrome — Liquid Glass on newest OS, materials otherwise; solid ink when forcing opaque.
    @ViewBuilder
    func humidorNavigationChrome(opaque: Bool = false) -> some View {
        if opaque {
            self
                .toolbarBackground(HumidorTheme.ink, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        } else if #available(iOS 26.0, *) {
            self
                .toolbarBackground(.automatic, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            self
                .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    @ViewBuilder
    func humidorTabBarChrome(opaque: Bool = false) -> some View {
        if opaque {
            self
                .toolbarBackground(HumidorTheme.ink, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
        } else if #available(iOS 26.0, *) {
            // Let the system Liquid Glass tab bar show through.
            self
                .toolbarBackground(.automatic, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
        } else {
            self
                .toolbarBackground(.ultraThinMaterial, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
        }
    }

    /// Serif principal title used across top-level screens.
    func humidorPrincipalTitle(_ title: String) -> some View {
        toolbar {
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(HumidorFont.display(.headline, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
            }
        }
    }
}
