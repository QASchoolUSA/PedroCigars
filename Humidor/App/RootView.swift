import SwiftUI

struct RootView: View {
    @EnvironmentObject private var auth: AuthService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("hasCompletedWelcomeTour") private var hasCompletedWelcomeTour = false

    var body: some View {
        Group {
            if !auth.isReady {
                BootstrapSplashView()
            } else if !hasCompletedWelcomeTour {
                WelcomeTourView(
                    onFinished: {
                        withAnimation(HumidorMotion.page(reduceMotion: reduceMotion)) {
                            hasCompletedWelcomeTour = true
                        }
                    },
                    onDemo: {
                        hasCompletedWelcomeTour = true
                        auth.enterDemo()
                    }
                )
            } else if auth.isAuthenticated {
                MainTabView()
            } else {
                AuthView()
            }
        }
        .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: auth.isReady)
        .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: hasCompletedWelcomeTour)
        .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: auth.isAuthenticated)
    }
}

/// Quiet branded hold while auth bootstrap finishes.
private struct BootstrapSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        ZStack {
            HumidorBackground(atmospheric: true)
            VStack(spacing: 20) {
                HumidorMark(size: 64)
                    .opacity(appear ? 1 : 0.7)
                    .scaleEffect(appear || reduceMotion ? 1 : 0.96)
                Text("Humidor")
                    .font(HumidorFont.display(.largeTitle, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                ProgressView()
                    .tint(HumidorTheme.brass)
                    .opacity(appear ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) {
                appear = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Humidor, loading")
    }
}
