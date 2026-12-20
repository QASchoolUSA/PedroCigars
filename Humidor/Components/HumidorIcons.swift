import SwiftUI

// MARK: - Brand mark

/// Cedar drawer + brass plaque monogram. Shared by tour, Auth, and app identity.
struct HumidorMark: View {
    var size: CGFloat = 120
    var showRing: Bool = true

    var body: some View {
        ZStack {
            if showRing {
                Circle()
                    .stroke(HumidorTheme.hairline, lineWidth: 1)
                    .frame(width: size, height: size)
            }

            RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [HumidorTheme.walnut, HumidorTheme.ink],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.58, height: size * 0.46)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                        .stroke(HumidorTheme.cedar.opacity(0.55), lineWidth: 1)
                )
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(HumidorTheme.brass)
                        .frame(width: size * 0.22, height: size * 0.035)
                        .offset(y: size * 0.07)
                }
                .overlay(alignment: .bottom) {
                    HStack(spacing: size * 0.04) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule()
                                .fill(HumidorTheme.cedar.opacity(0.45))
                                .frame(width: size * 0.035, height: size * 0.12)
                        }
                    }
                    .offset(y: -size * 0.08)
                }
                .shadow(color: Color.black.opacity(0.35), radius: size * 0.06, y: size * 0.04)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Humidor type glyphs

struct HumidorTypeGlyph: View {
    let type: HumidorType
    var size: CGFloat = 48

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(HumidorTheme.smoke)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(HumidorTheme.hairline, lineWidth: 1)
                )

            Image(systemName: type.systemImage)
                .font(.system(size: size * 0.36, weight: .medium))
                .foregroundStyle(HumidorTheme.brass)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Screen / tour illustrations

enum TourIllustrationKind: Hashable {
    case brand
    case cabinet
    case add
    case worth
    case ready
}

struct TourIllustration: View {
    let kind: TourIllustrationKind
    var appear: Bool = true

    var body: some View {
        Group {
            switch kind {
            case .brand:
                HumidorMark(size: 140)
            case .cabinet:
                CabinetSceneIllustration()
            case .add:
                AddSceneIllustration()
            case .worth:
                WorthSceneIllustration()
            case .ready:
                ReadySealIllustration()
            }
        }
        .frame(height: 168)
        .accessibilityHidden(true)
    }
}

struct CabinetSceneIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                .fill(HumidorTheme.walnut)
                .overlay(
                    RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                        .stroke(HumidorTheme.hairline, lineWidth: 1)
                )
                .frame(width: 148, height: 128)

            VStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { _ in
                            Capsule()
                                .fill(row == 1 ? HumidorTheme.brass.opacity(0.55) : HumidorTheme.cedar.opacity(0.4))
                                .frame(width: 10, height: 28)
                        }
                    }
                }
            }
        }
    }
}

struct AddSceneIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                .fill(HumidorTheme.walnut)
                .overlay(
                    RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                        .stroke(HumidorTheme.hairline, lineWidth: 1)
                )
                .frame(width: 160, height: 120)

            // Band crop frame language
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(HumidorTheme.brass, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(width: 108, height: 52)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [HumidorTheme.cedar, HumidorTheme.brass.opacity(0.7)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 88, height: 22)
                .overlay(
                    Capsule()
                        .stroke(HumidorTheme.ash.opacity(0.15), lineWidth: 0.5)
                )
        }
    }
}

struct WorthSceneIllustration: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                .fill(HumidorTheme.walnut)
                .overlay(
                    RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                        .stroke(HumidorTheme.hairline, lineWidth: 1)
                )
                .frame(width: 160, height: 120)

            VStack(alignment: .leading, spacing: 14) {
                Text("$")
                    .font(HumidorFont.display(28, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)

                Rectangle()
                    .fill(HumidorTheme.brass)
                    .frame(width: 36, height: 2)
                    .clipShape(Capsule())

                HStack(alignment: .bottom, spacing: 8) {
                    ForEach([0.45, 0.7, 1.0, 0.55], id: \.self) { h in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(HumidorTheme.brass.opacity(0.35 + h * 0.45))
                            .frame(width: 14, height: 18 + 28 * h)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 36)
        }
    }
}

struct ReadySealIllustration: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(HumidorTheme.cedar.opacity(0.5), lineWidth: 1.5)
                .frame(width: 112, height: 112)
            Circle()
                .stroke(HumidorTheme.hairline, lineWidth: 1)
                .frame(width: 96, height: 96)

            VStack(spacing: 6) {
                Capsule()
                    .fill(HumidorTheme.brass)
                    .frame(width: 28, height: 3)
                Text("H")
                    .font(HumidorFont.display(36, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                Capsule()
                    .fill(HumidorTheme.brass)
                    .frame(width: 28, height: 3)
            }
        }
    }
}

struct RanksPodiumGlyph: View {
    var size: CGFloat = 28

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            podiumBar(height: size * 0.55, fill: HumidorTheme.muted.opacity(0.5))
            podiumBar(height: size * 0.85, fill: HumidorTheme.brass)
            podiumBar(height: size * 0.4, fill: HumidorTheme.muted.opacity(0.4))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func podiumBar(height: CGFloat, fill: Color) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
            .frame(width: size * 0.22, height: height)
    }
}

struct ScreenGlyph: View {
    enum Kind {
        case cabinet
        case add
        case worth
        case ranks
        case empty
    }

    let kind: Kind
    var size: CGFloat = 36

    var body: some View {
        Group {
            switch kind {
            case .cabinet:
                HumidorTypeGlyph(type: .home, size: size)
            case .add:
                AddSceneIllustration()
                    .scaleEffect(size / 120)
                    .frame(width: size, height: size)
                    .clipped()
            case .worth:
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: size * 0.55, weight: .light))
                    .foregroundStyle(HumidorTheme.brass)
            case .ranks:
                RanksPodiumGlyph(size: size * 0.75)
            case .empty:
                HumidorMark(size: size, showRing: false)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Thin RH gauge arc against target — used on ClimateCard.
struct RHArcGauge: View {
    let rh: Double
    let target: Double
    var range: ClosedRange<Double> = 55...80

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .trim(from: 0.12, to: 0.88)
                    .stroke(HumidorTheme.smoke, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(90))

                Circle()
                    .trim(from: 0.12, to: 0.12 + 0.76 * progress(rh))
                    .stroke(
                        arcColor,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))

                // Target tick
                Capsule()
                    .fill(HumidorTheme.brass)
                    .frame(width: 2, height: 8)
                    .offset(y: -side / 2 + 2)
                    .rotationEffect(.degrees(-144 + 288 * progress(target)))
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var arcColor: Color {
        let delta = abs(rh - target)
        if delta <= 2 { return HumidorTheme.success }
        if delta <= 5 { return HumidorTheme.warning }
        return HumidorTheme.danger
    }

    private func progress(_ value: Double) -> CGFloat {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return CGFloat((clamped - range.lowerBound) / (range.upperBound - range.lowerBound))
    }
}
