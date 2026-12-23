import Foundation

public actor LeaderboardService {
    public static let shared = LeaderboardService()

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

    public func fetchLeaderboard(
        currentUserId: UUID?,
        currentUserValueCents: Int,
        currentUserStickCount: Int,
        currentDisplayName: String
    ) async -> [LeaderboardEntry] {
        if let rest {
            do {
                let rows: [RemoteLeaderboardRow] = try await rest.select(
                    table: "leaderboard_snapshots",
                    queryItems: [
                        URLQueryItem(name: "select", value: "*"),
                        URLQueryItem(name: "order", value: "total_value_cents.desc"),
                        URLQueryItem(name: "limit", value: "50")
                    ],
                    as: [RemoteLeaderboardRow].self
                )

                if !rows.isEmpty {
                    return rows.enumerated().map { index, row in
                        LeaderboardEntry(
                            id: row.user_id,
                            rank: index + 1,
                            displayName: row.is_anonymous ? "Anonymous Collector" : row.display_name,
                            totalValueCents: row.total_value_cents,
                            stickCount: row.stick_count,
                            isCurrentUser: row.user_id == currentUserId,
                            isAnonymous: row.is_anonymous
                        )
                    }
                }
            } catch {
                // Fall through to demo board.
            }
        }

        return Self.demoBoard(
            currentUserId: currentUserId,
            currentUserValueCents: currentUserValueCents,
            currentUserStickCount: currentUserStickCount,
            currentDisplayName: currentDisplayName
        )
    }

    public func publishSnapshot(
        userId: UUID,
        displayName: String,
        totalValueCents: Int,
        stickCount: Int,
        optIn: Bool,
        anonymized: Bool
    ) async {
        guard optIn, let rest else { return }
        let payload = RemoteLeaderboardRow(
            user_id: userId,
            display_name: displayName,
            total_value_cents: totalValueCents,
            stick_count: stickCount,
            is_anonymous: anonymized,
            updated_at: .now
        )
        try? await rest.upsert(table: "leaderboard_snapshots", row: payload)
    }

    private static func demoBoard(
        currentUserId: UUID?,
        currentUserValueCents: Int,
        currentUserStickCount: Int,
        currentDisplayName: String
    ) -> [LeaderboardEntry] {
        var entries: [LeaderboardEntry] = [
            .init(id: StableUUID.from("leaderboard.demo.cedar"), rank: 1, displayName: "Cedar & Smoke", totalValueCents: 184_500, stickCount: 312),
            .init(id: StableUUID.from("leaderboard.demo.harry"), rank: 2, displayName: "Habano Harry", totalValueCents: 142_200, stickCount: 240),
            .init(id: StableUUID.from("leaderboard.demo.anon"), rank: 3, displayName: "Anonymous Collector", totalValueCents: 118_750, stickCount: 198, isAnonymous: true),
            .init(id: StableUUID.from("leaderboard.demo.ben"), rank: 4, displayName: "Box-Pressed Ben", totalValueCents: 96_400, stickCount: 165),
            .init(id: StableUUID.from("leaderboard.demo.vince"), rank: 5, displayName: "Vitola Vince", totalValueCents: 78_900, stickCount: 140)
        ]

        let you = LeaderboardEntry(
            id: currentUserId ?? UUID(),
            rank: 0,
            displayName: currentDisplayName,
            totalValueCents: max(currentUserValueCents, 1_200),
            stickCount: max(currentUserStickCount, 1),
            isCurrentUser: true
        )
        entries.append(you)
        let sorted = entries.sorted { $0.totalValueCents > $1.totalValueCents }
        return sorted.enumerated().map { index, entry in
            LeaderboardEntry(
                id: entry.id,
                rank: index + 1,
                displayName: entry.displayName,
                totalValueCents: entry.totalValueCents,
                stickCount: entry.stickCount,
                isCurrentUser: entry.isCurrentUser,
                isAnonymous: entry.isAnonymous
            )
        }
    }
}

private struct RemoteLeaderboardRow: Codable {
    let user_id: UUID
    let display_name: String
    let total_value_cents: Int
    let stick_count: Int
    let is_anonymous: Bool
    let updated_at: Date
}
