import SwiftUI

struct WelcomeTourView: View {
    var onFinished: () -> Void
    var onDemo: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pageIndex = 0
    @State private var pageAppear = false
    @State private var exiting = false

    private let pages = WelcomeTourPageModel.pages

    var body: some View {
        ZStack {
            HumidorBackground(atmospheric: true)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if pageIndex < pages.count - 1 {
                        Button("Skip") { finish() }
                            .font(HumidorFont.body(15, weight: .medium))
                            .foregroundStyle(HumidorTheme.mist)
                            .accessibilityLabel("Skip welcome tour")
                    }
                }
                .frame(height: 44)
                .padding(.horizontal, HumidorTheme.pagePadding)

                TabView(selection: $pageIndex) {
                    ForEach(pages) { page in
                        WelcomeTourPageView(page: page, appear: pageAppear && pageIndex == page.id)
                            .tag(page.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: pageIndex)

                pageDots
                    .padding(.bottom, 20)

                VStack(spacing: 10) {
                    Button(action: advanceOrFinish) {
                        Text(pageIndex == pages.count - 1 ? "Get started" : "Continue")
                    }
                    .buttonStyle(BrassButtonStyle())

                    if onDemo != nil {
                        Button(action: enterDemo) {
                            Text("Continue in demo mode")
                                .font(HumidorFont.body(.subheadline, weight: .medium))
                                .foregroundStyle(HumidorTheme.brass)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 48)
                                .overlay(
                                    RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                                        .stroke(HumidorTheme.brass, lineWidth: 1)
                                )
                        }
                        .accessibilityLabel("Continue in demo mode")
                    }
                }
                .padding(.horizontal, HumidorTheme.pagePadding)
                .padding(.bottom, 28)
            }
            .opacity(exiting ? 0 : 1)
            .offset(y: exiting && !reduceMotion ? -12 : 0)
        }
        .onAppear { triggerAppear() }
        .onChange(of: pageIndex) { _, _ in
            HumidorHaptics.selection()
            pageAppear = false
            triggerAppear()
        }
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(pages) { page in
                Capsule()
                    .fill(page.id == pageIndex ? HumidorTheme.brass : HumidorTheme.muted.opacity(0.45))
                    .frame(width: page.id == pageIndex ? 18 : 7, height: 7)
                    .animation(HumidorMotion.page(reduceMotion: reduceMotion), value: pageIndex)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(pageIndex + 1) of \(pages.count)")
    }

    private func advanceOrFinish() {
        HumidorHaptics.light()
        if pageIndex < pages.count - 1 {
            withAnimation(HumidorMotion.page(reduceMotion: reduceMotion)) {
                pageIndex += 1
            }
        } else {
            finish()
        }
    }

    private func enterDemo() {
        HumidorHaptics.success()
        onDemo?()
    }

    private func finish() {
        HumidorHaptics.success()
        if reduceMotion {
            onFinished()
            return
        }
        withAnimation(HumidorMotion.appear) {
            exiting = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            onFinished()
        }
    }

    private func triggerAppear() {
        DispatchQueue.main.async {
            pageAppear = true
        }
    }
}
