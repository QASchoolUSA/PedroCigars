import SwiftUI
import AuthenticationServices

struct AuthView: View {
    @EnvironmentObject private var auth: AuthService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var email = ""
    @State private var appear = false

    private var emailTrimmed: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmitEmail: Bool {
        !emailTrimmed.isEmpty
    }

    var body: some View {
        ZStack {
            HumidorBackground(atmospheric: true)

            VStack(spacing: 0) {
                Spacer()

                VStack(alignment: .leading, spacing: 20) {
                    HumidorMark(size: 72)
                        .opacity(appear ? 1 : 0)
                        .scaleEffect(appear || reduceMotion ? 1 : 0.94)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Humidor")
                            .font(HumidorFont.display(.largeTitle, weight: .medium))
                            .foregroundStyle(HumidorTheme.ash)
                            .accessibilityAddTraits(.isHeader)

                        Rectangle()
                            .fill(HumidorTheme.brass)
                            .frame(width: HumidorTheme.brassRuleWidth, height: HumidorTheme.brassRuleHeight)
                            .clipShape(Capsule())

                        Text("Every stick. Every dollar.")
                            .font(HumidorFont.body(.body))
                            .foregroundStyle(HumidorTheme.mist)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, HumidorTheme.pagePadding)
                .opacity(appear ? 1 : 0)
                .offset(y: appear || reduceMotion ? 0 : 12)

                Spacer()

                VStack(spacing: 12) {
                    SignInWithAppleButton(.signIn) { request in
                        request.requestedScopes = [.fullName, .email]
                    } onCompletion: { result in
                        Task {
                            switch result {
                            case .success(let authResult):
                                if let credential = authResult.credential as? ASAuthorizationAppleIDCredential {
                                    await auth.signInWithApple(credential: credential)
                                }
                            case .failure(let error):
                                auth.errorMessage = error.localizedDescription
                            }
                        }
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 52)
                    // Keep Apple’s system corner geometry — do not clip.

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Or continue with email")
                            .font(HumidorFont.body(.caption, weight: .medium))
                            .foregroundStyle(HumidorTheme.muted)

                        HStack(spacing: 10) {
                            TextField("Email", text: $email)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.emailAddress)
                                .autocorrectionDisabled()
                                .humidorField()
                                .frame(minHeight: 52)

                            Button {
                                HumidorHaptics.light()
                                Task { await auth.signInWithEmail(email) }
                            } label: {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(HumidorTheme.ink.opacity(canSubmitEmail ? 1 : 0.45))
                                    .frame(width: 52, height: 52)
                                    .background(HumidorTheme.brass.opacity(canSubmitEmail ? 1 : 0.45))
                                    .clipShape(RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous))
                            }
                            .disabled(!canSubmitEmail)
                            .accessibilityLabel("Send magic link")
                        }
                    }

                    Button {
                        HumidorHaptics.light()
                        auth.enterDemo()
                    } label: {
                        Text("Continue in demo mode")
                            .font(HumidorFont.body(.body, weight: .medium))
                            .foregroundStyle(HumidorTheme.brass)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 52)
                            .overlay(
                                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                                    .stroke(HumidorTheme.brass, lineWidth: 1)
                            )
                    }
                    .accessibilityLabel("Continue in demo mode")

                    if let message = auth.errorMessage {
                        Text(message)
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(message.lowercased().contains("check your email")
                                             ? HumidorTheme.success
                                             : HumidorTheme.warning)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, HumidorTheme.pagePadding)
                .padding(.bottom, 36)
                .opacity(appear ? 1 : 0)
                .offset(y: appear || reduceMotion ? 0 : 8)
            }
        }
        .onAppear {
            withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) {
                appear = true
            }
        }
    }
}
