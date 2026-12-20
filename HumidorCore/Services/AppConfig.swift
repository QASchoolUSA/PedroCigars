import Foundation

public struct AppConfig: Sendable {
    public let supabaseURL: URL?
    public let supabaseAnonKey: String
    public let isDemoMode: Bool

    public static let shared: AppConfig = .load()

    public init(supabaseURL: URL?, supabaseAnonKey: String) {
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.isDemoMode = supabaseAnonKey.contains("demo") || supabaseURL?.host?.contains("demo") == true
    }

    public static func load() -> AppConfig {
        guard
            let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
            let dict = NSDictionary(contentsOf: url) as? [String: String],
            let rawURL = dict["SUPABASE_URL"],
            let key = dict["SUPABASE_ANON_KEY"]
        else {
            return AppConfig(supabaseURL: nil, supabaseAnonKey: "demo-anon-key")
        }
        return AppConfig(supabaseURL: URL(string: rawURL), supabaseAnonKey: key)
    }
}
