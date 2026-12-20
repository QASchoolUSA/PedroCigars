import SwiftUI
import UIKit

/// Full-screen smoked ritual — photographic smoke, quiet typography, no ember tip.
struct SmokeCelebrationView: View {
    let title: String
    var subtitle: String? = nil
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var textVisible = false
    @State private var dismissTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black
                .opacity(appeared ? 1 : 0)
                .ignoresSafeArea()

            // Self-timed Metal view — avoids 60fps SwiftUI TimelineView churn.
            SmokePlumeMetalView(
                intensity: appeared ? 1.0 : 0,
                isPaused: reduceMotion || !appeared,
                frozenElapsed: reduceMotion ? 2.2 : nil
            )
            .opacity(appeared ? 1 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(appeared ? 0.55 : 0), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 140)
                Spacer(minLength: 0)
                LinearGradient(
                    colors: [.clear, Color.black.opacity(appeared ? 0.5 : 0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 160)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            caption
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("Smoked. \(title)")
        .accessibilityHint("Double tap to dismiss")
        .onAppear { start() }
        .onDisappear { dismissTask?.cancel() }
    }

    private var caption: some View {
        VStack(spacing: 14) {
            Text("Smoked")
                .font(HumidorFont.display(.title, weight: .medium))
                .foregroundStyle(HumidorTheme.ash)
                .opacity(textVisible ? 1 : 0)
                .offset(y: textVisible || reduceMotion ? 0 : 10)

            Text(title)
                .font(HumidorFont.body(.body, weight: .medium))
                .foregroundStyle(HumidorTheme.mist)
                .multilineTextAlignment(.center)
                .opacity(textVisible ? 1 : 0)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(HumidorTheme.mist)
                    .multilineTextAlignment(.center)
                    .opacity(textVisible ? 0.92 : 0)
            }

            Rectangle()
                .fill(HumidorTheme.ash.opacity(0.35))
                .frame(width: textVisible ? 36 : 0, height: 1)
                .padding(.top, 2)
                .opacity(textVisible ? 1 : 0)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 26)
        .frame(maxWidth: 300)
        .background {
            RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                .fill(Color.black.opacity(textVisible ? 0.38 : 0))
                .overlay {
                    RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(textVisible ? 0.22 : 0)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                        .stroke(Color.white.opacity(textVisible ? 0.08 : 0), lineWidth: 1)
                )
        }
        .opacity(textVisible ? 1 : 0)
        .scaleEffect(textVisible || reduceMotion ? 1 : 0.97)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .offset(y: -20)
        .padding(.horizontal, HumidorTheme.pagePadding)
    }

    private func start() {
        SmokePlumeMetalResources.prewarm()
        HumidorHaptics.success()
        withAnimation(.easeOut(duration: reduceMotion ? 0.25 : 0.45)) {
            appeared = true
        }
        let textAnim: Animation? = reduceMotion ? nil : .spring(duration: 0.62, bounce: 0.06).delay(0.55)
        withAnimation(textAnim) {
            textVisible = true
        }
        dismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: reduceMotion ? 2_000_000_000 : 4_600_000_000)
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        dismissTask?.cancel()
        dismissTask = nil
        withAnimation(.easeIn(duration: reduceMotion ? 0.12 : 0.4)) {
            textVisible = false
            appeared = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.1 : 0.42)) {
            onFinished()
        }
    }
}

// MARK: - Window-level presenter

@MainActor
enum SmokeCelebrationPresenter {
    private static var hostController: UIHostingController<SmokeCelebrationView>?
    private static var containerView: UIView?

    static func present(title: String, subtitle: String?) {
        SmokePlumeMetalResources.prewarm()
        dismiss(animated: false)
        guard let window = keyWindow else { return }

        let root = SmokeCelebrationView(title: title, subtitle: subtitle) {
            dismiss(animated: true)
        }
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        host.view.frame = window.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        let container = UIView(frame: window.bounds)
        container.backgroundColor = .clear
        container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.alpha = 0
        container.addSubview(host.view)
        host.view.frame = container.bounds

        window.addSubview(container)
        hostController = host
        containerView = container

        // Fade in after the hosting view is in the hierarchy — feels instant, no pop-lag.
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            container.alpha = 1
        }
    }

    static func dismiss(animated: Bool = true) {
        let container = containerView
        hostController = nil
        containerView = nil
        guard let container else { return }
        if animated {
            UIView.animate(withDuration: 0.28, animations: {
                container.alpha = 0
            }, completion: { _ in
                container.removeFromSuperview()
            })
        } else {
            container.removeFromSuperview()
        }
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first
    }
}

struct SmokeCelebrationEvent: Identifiable, Equatable {
    let id: UUID
    let title: String
    let subtitle: String?

    init(title: String, subtitle: String? = nil) {
        self.id = UUID()
        self.title = title
        self.subtitle = subtitle
    }
}
