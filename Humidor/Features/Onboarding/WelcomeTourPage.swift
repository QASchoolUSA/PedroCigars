import SwiftUI

struct WelcomeTourPageModel: Identifiable, Hashable {
    let id: Int
    let title: String
    let body: String
    let illustration: TourIllustrationKind

    static let pages: [WelcomeTourPageModel] = [
        WelcomeTourPageModel(
            id: 0,
            title: "Humidor",
            body: "Every stick. Every dollar.",
            illustration: .brand
        ),
        WelcomeTourPageModel(
            id: 1,
            title: "Cabinet",
            body: "Give every stick a home. Multiple humidors, one collection.",
            illustration: .cabinet
        ),
        WelcomeTourPageModel(
            id: 2,
            title: "Add with care",
            body: "Scan, photograph a band, or enter by hand — you confirm every match.",
            illustration: .add
        ),
        WelcomeTourPageModel(
            id: 3,
            title: "Worth & ranks",
            body: "Estimates roll up quietly. Join the board only if you choose.",
            illustration: .worth
        ),
        WelcomeTourPageModel(
            id: 4,
            title: "Ready",
            body: "Sign in or try demo. Sensors are optional — add one later.",
            illustration: .ready
        )
    ]
}

struct WelcomeTourPageView: View {
    let page: WelcomeTourPageModel
    let appear: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            TourIllustration(kind: page.illustration)
                .scaleEffect(visualScale)
                .opacity(phase >= 1 ? 1 : 0)

            Spacer(minLength: 36)

            VStack(alignment: .leading, spacing: 14) {
                Text(page.title)
                    .font(HumidorFont.display(page.illustration == .brand ? 44 : 34, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .accessibilityAddTraits(.isHeader)
                    .opacity(phase >= 3 ? 1 : 0)
                    .offset(y: phase >= 3 || reduceMotion ? 0 : 10)

                Rectangle()
                    .fill(HumidorTheme.brass)
                    .frame(
                        width: phase >= 2 ? HumidorTheme.brassRuleWidth : 0,
                        height: HumidorTheme.brassRuleHeight
                    )
                    .clipShape(Capsule())

                Text(page.body)
                    .font(HumidorFont.body(17))
                    .foregroundStyle(HumidorTheme.mist)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(phase >= 4 ? 1 : 0)
                    .offset(y: phase >= 4 || reduceMotion ? 0 : 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 48)
        }
        .padding(.horizontal, HumidorTheme.pagePadding)
        .onChange(of: appear) { _, newValue in
            if newValue {
                runEntrance()
            } else {
                phase = 0
            }
        }
        .onAppear {
            if appear { runEntrance() }
        }
    }

    private var visualScale: CGFloat {
        if reduceMotion { return 1 }
        return phase >= 1 ? 1 : 0.94
    }

    private func runEntrance() {
        phase = 0
        if reduceMotion {
            phase = 4
            return
        }
        withAnimation(HumidorMotion.appear) { phase = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(HumidorMotion.appear) { phase = 2 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            withAnimation(HumidorMotion.appear) { phase = 3 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(HumidorMotion.appear) { phase = 4 }
        }
    }
}
