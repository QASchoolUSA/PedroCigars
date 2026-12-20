import SwiftUI
import SwiftData

struct RanksView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \HumidorEntity.createdAt) private var humidors: [HumidorEntity]
    @State private var entries: [LeaderboardEntry] = []
    @State private var sortByValue = true
    @State private var isLoading = false
    @State private var loadFailed = false
    @State private var appear = false

    private var isOptedIn: Bool {
        auth.profile?.leaderboardOptIn ?? false
    }

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        if !isOptedIn {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Ranks stay private")
                                    .font(HumidorFont.display(.title3, weight: .medium))
                                    .foregroundStyle(HumidorTheme.ash)
                                Text("Opt in under You to appear on the board. Value stays private until then.")
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(HumidorTheme.mist)
                                Button("Open You") {
                                    appState.selectedTab = .you
                                }
                                .buttonStyle(SecondaryButtonStyle())
                            }
                            .padding(HumidorTheme.cardPadding)
                            .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))
                        } else {
                            VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
                                HumidorSegmentedControl(
                                    options: [(true, "Market value"), (false, "Stick count")],
                                    selection: $sortByValue
                                )

                                if isLoading && entries.isEmpty {
                                    ProgressView()
                                        .tint(HumidorTheme.brass)
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                } else if loadFailed && entries.isEmpty {
                                    EmptyStateView(
                                        title: "Couldn’t load ranks",
                                        message: "Pull to refresh, or try again in a moment.",
                                        glyph: .empty,
                                        actionTitle: "Retry"
                                    ) {
                                        Task { await reload() }
                                    }
                                } else if sortedEntries.isEmpty {
                                    EmptyStateView(
                                        title: "No collectors yet",
                                        message: "Be the first on the board — your collection is ready.",
                                        glyph: .empty
                                    )
                                } else {
                                    if isLoading {
                                        ProgressView()
                                            .tint(HumidorTheme.brass)
                                            .frame(maxWidth: .infinity)
                                    }

                                    if let podium = podiumEntries, !podium.isEmpty {
                                        podiumStrip(podium)
                                            .humidorStaggerAppear(index: 0, appear: appear, reduceMotion: reduceMotion)
                                    }

                                    VStack(spacing: HumidorTheme.rowGap) {
                                        ForEach(Array(listEntries.enumerated()), id: \.element.id) { index, entry in
                                            rankRow(entry)
                                                .humidorStaggerAppear(index: index + 1, appear: appear, reduceMotion: reduceMotion)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("Ranks")
            .navigationBarTitleDisplayMode(.inline)
            .humidorPrincipalTitle("Ranks")
            .humidorNavigationChrome()
            .task {
                if isOptedIn {
                    await reload()
                }
                withAnimation(HumidorMotion.appear(reduceMotion: reduceMotion)) { appear = true }
            }
            .refreshable {
                if isOptedIn {
                    await reload()
                }
            }
            .onChange(of: isOptedIn) { _, optedIn in
                if optedIn {
                    Task { await reload() }
                } else {
                    entries = []
                }
            }
        }
    }

    private var sortedEntries: [LeaderboardEntry] {
        if sortByValue {
            return entries
        }
        return entries
            .sorted { $0.stickCount > $1.stickCount }
            .enumerated()
            .map { index, entry in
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

    private var podiumEntries: [LeaderboardEntry]? {
        let top = Array(sortedEntries.prefix(3))
        return top.isEmpty ? nil : top
    }

    private var listEntries: [LeaderboardEntry] {
        Array(sortedEntries.dropFirst(min(3, sortedEntries.count)))
    }

    private func podiumStrip(_ top: [LeaderboardEntry]) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            podiumSlot(entry(at: 1, in: top), height: 72, rank: 2)
            podiumSlot(entry(at: 0, in: top), height: 96, rank: 1, highlight: true)
            podiumSlot(entry(at: 2, in: top), height: 56, rank: 3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func entry(at index: Int, in top: [LeaderboardEntry]) -> LeaderboardEntry? {
        guard index < top.count else { return nil }
        return top[index]
    }

    @ViewBuilder
    private func podiumSlot(_ entry: LeaderboardEntry?, height: CGFloat, rank: Int, highlight: Bool = false) -> some View {
        VStack(spacing: 8) {
            if let entry {
                Text(entry.isCurrentUser ? "You" : entry.displayName)
                    .font(HumidorFont.body(.caption, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .lineLimit(1)
                Text(sortByValue ? MoneyFormat.dollars(entry.totalValueCents) : "\(entry.stickCount) sticks")
                    .font(HumidorFont.mono(.caption2))
                    .foregroundStyle(HumidorTheme.mist)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("—")
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
            }

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                    .fill(highlight ? HumidorTheme.brass.opacity(0.22) : HumidorTheme.smoke)
                    .overlay(
                        RoundedRectangle(cornerRadius: HumidorTheme.controlRadius, style: .continuous)
                            .stroke(highlight ? HumidorTheme.brass.opacity(0.55) : HumidorTheme.hairline, lineWidth: 1)
                    )
                    .frame(height: height)

                Text("#\(rank)")
                    .font(HumidorFont.display(highlight ? .title2 : .headline, weight: .medium))
                    .foregroundStyle(highlight ? HumidorTheme.brass : HumidorTheme.muted)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func rankRow(_ entry: LeaderboardEntry) -> some View {
        HStack(spacing: 12) {
            Text("#\(entry.rank)")
                .font(HumidorFont.mono(.subheadline))
                .foregroundStyle(HumidorTheme.muted)
                .frame(width: 36, alignment: .leading)
                .monospacedDigit()

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.isCurrentUser ? "\(entry.displayName) (you)" : entry.displayName)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                Text(sortByValue ? "\(entry.stickCount) sticks" : MoneyFormat.dollars(entry.totalValueCents))
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
            }
            Spacer(minLength: 8)
            Text(sortByValue ? MoneyFormat.dollars(entry.totalValueCents) : "\(entry.stickCount)")
                .font(HumidorFont.mono(.subheadline))
                .foregroundStyle(HumidorTheme.ash)
                .monospacedDigit()
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground(raised: entry.isCurrentUser))
        .overlay(
            RoundedRectangle(cornerRadius: HumidorTheme.cardRadius, style: .continuous)
                .stroke(
                    entry.isCurrentUser ? HumidorTheme.brass.opacity(0.35) : .clear,
                    lineWidth: 1
                )
        )
        .accessibilityElement(children: .combine)
    }

    private func reload() async {
        isLoading = true
        loadFailed = false
        defer { isLoading = false }
        let value = appState.portfolioValueCents(humidors: humidors)
        let sticks = appState.stickCount(humidors: humidors)
        let profile = auth.profile
        entries = await LeaderboardService.shared.fetchLeaderboard(
            currentUserId: profile?.id,
            currentUserValueCents: value,
            currentUserStickCount: sticks,
            currentDisplayName: profile?.displayName ?? "You"
        )

        if let profile, profile.leaderboardOptIn {
            await LeaderboardService.shared.publishSnapshot(
                userId: profile.id,
                displayName: profile.displayName,
                totalValueCents: value,
                stickCount: sticks,
                optIn: true,
                anonymized: profile.showAnonymizedRank
            )
        }
    }
}
