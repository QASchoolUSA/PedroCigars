import Foundation
import AuthenticationServices

public struct AuthSessionInfo: Sendable {
    public let userId: UUID
    public let email: String?
    public let accessToken: String
}

@MainActor
public final class AuthService: ObservableObject {
    @Published public private(set) var session: AuthSessionInfo?
    @Published public private(set) var profile: Profile?
    @Published public private(set) var isLoading = false
    /// False until `bootstrap()` finishes — avoids Auth flash for returning sessions.
    @Published public private(set) var isReady = false
    @Published public var errorMessage: String?
    @Published public var isDemoAuthenticated = false

    public var isAuthenticated: Bool {
        session != nil || isDemoAuthenticated
    }

    private let config: AppConfig
    private let rest: SupabaseREST?

    public init(config: AppConfig = .shared) {
        self.config = config
        if let url = config.supabaseURL, !config.isDemoMode {
            self.rest = SupabaseREST(baseURL: url, anonKey: config.supabaseAnonKey)
        } else {
            self.rest = nil
        }
    }

    public func bootstrap() async {
        // Session persistence can be added via Keychain; demo starts logged out.
        isReady = true
    }

    public func signInWithEmail(_ email: String) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        guard let rest, !config.isDemoMode else {
            enterDemo(displayName: email.split(separator: "@").first.map(String.init) ?? "Collector")
            return
        }

        do {
            try await rest.signInWithOTP(email: email)
            errorMessage = "Check your email for a magic link."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func enterDemo(displayName: String = "Collector") {
        isDemoAuthenticated = true
        profile = Profile(displayName: displayName, leaderboardOptIn: false)
    }

    public func signInWithApple(credential: ASAuthorizationAppleIDCredential) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        let name = [credential.fullName?.givenName, credential.fullName?.familyName]
            .compactMap { $0 }
            .joined(separator: " ")

        guard let rest, !config.isDemoMode else {
            enterDemo(displayName: name.isEmpty ? "Collector" : name)
            return
        }

        guard
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8)
        else {
            errorMessage = "Unable to read Apple identity token."
            return
        }

        do {
            let authSession = try await rest.signInWithApple(idToken: idToken)
            session = AuthSessionInfo(
                userId: authSession.user.id,
                email: authSession.user.email,
                accessToken: authSession.accessToken
            )
            await loadOrCreateProfile(
                userId: authSession.user.id,
                email: authSession.user.email,
                preferredName: name.isEmpty ? nil : name
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func signOut() async {
        if let rest {
            await rest.signOut()
        }
        session = nil
        profile = nil
        isDemoAuthenticated = false
    }

    public func updateProfile(_ profile: Profile) {
        self.profile = profile
    }

    private func loadOrCreateProfile(userId: UUID, email: String?, preferredName: String? = nil) async {
        guard let rest else { return }
        do {
            let rows: [RemoteProfile] = try await rest.select(
                table: "profiles",
                queryItems: [
                    URLQueryItem(name: "id", value: "eq.\(userId.uuidString)"),
                    URLQueryItem(name: "select", value: "*"),
                    URLQueryItem(name: "limit", value: "1")
                ],
                as: [RemoteProfile].self
            )

            if let remote = rows.first {
                profile = remote.asProfile
            } else {
                let created = Profile(
                    id: userId,
                    displayName: preferredName ?? email?.split(separator: "@").first.map(String.init) ?? "Collector"
                )
                try await rest.upsert(table: "profiles", row: RemoteProfile(from: created))
                profile = created
            }
        } catch {
            profile = Profile(
                id: userId,
                displayName: preferredName ?? "Collector"
            )
        }
    }
}

private struct RemoteProfile: Codable {
    let id: UUID
    let display_name: String
    let avatar_url: String?
    let leaderboard_opt_in: Bool
    let show_anonymized_rank: Bool
    let city: String?
    let created_at: Date

    init(from profile: Profile) {
        id = profile.id
        display_name = profile.displayName
        avatar_url = profile.avatarURL
        leaderboard_opt_in = profile.leaderboardOptIn
        show_anonymized_rank = profile.showAnonymizedRank
        city = profile.city
        created_at = profile.createdAt
    }

    var asProfile: Profile {
        Profile(
            id: id,
            displayName: display_name,
            avatarURL: avatar_url,
            leaderboardOptIn: leaderboard_opt_in,
            showAnonymizedRank: show_anonymized_rank,
            city: city,
            createdAt: created_at
        )
    }
}
