import SwiftUI
import SwiftData

struct ProfileView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \HumidorEntity.createdAt) private var humidors: [HumidorEntity]

    @State private var displayName = ""
    @State private var city = ""
    @State private var optIn = false
    @State private var anonymized = true
    @State private var saved = false
    @State private var showWelcomeTour = false
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            ZStack {
                HumidorBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: HumidorTheme.sectionGap) {
                        identityHero
                        identitySection
                        privacySection
                        valuationSection
                        collectionSection
                        actionsSection
                        aboutSection
                    }
                    .padding(HumidorTheme.pagePadding)
                }
            }
            .navigationTitle("You")
            .navigationBarTitleDisplayMode(.inline)
            .humidorPrincipalTitle("You")
            .humidorNavigationChrome()
            .fullScreenCover(isPresented: $showWelcomeTour) {
                WelcomeTourView {
                    showWelcomeTour = false
                }
            }
            .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    Task { await auth.signOut() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You’ll need to sign in again to sync across devices.")
            }
            .onAppear {
                displayName = auth.profile?.displayName ?? "Collector"
                city = auth.profile?.city ?? ""
                optIn = auth.profile?.leaderboardOptIn ?? false
                anonymized = auth.profile?.showAnonymizedRank ?? true
            }
        }
    }

    private var identityHero: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(HumidorTheme.smoke)
                    .overlay(Circle().stroke(HumidorTheme.hairline, lineWidth: 1))
                Text(String((displayName.isEmpty ? "C" : displayName).prefix(1)).uppercased())
                    .font(HumidorFont.display(.title2, weight: .medium))
                    .foregroundStyle(HumidorTheme.brass)
            }
            .frame(width: 64, height: 64)

            VStack(alignment: .leading, spacing: 4) {
                Text(displayName.isEmpty ? "Collector" : displayName)
                    .font(HumidorFont.display(.title3, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                Text(city.isEmpty ? "Your cabinet" : city)
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(HumidorTheme.mist)
            }
            Spacer(minLength: 0)
        }
        .padding(HumidorTheme.cardPadding)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius, material: true))
        .humidorHeroDepth()
    }

    private var identitySection: some View {
        profileBlock(title: "Identity") {
            VStack(spacing: 10) {
                TextField("Display name", text: $displayName)
                    .humidorField()
                TextField("City (optional)", text: $city)
                    .humidorField()
            }
        }
    }

    private var privacySection: some View {
        profileBlock(
            title: "Privacy",
            footer: "Off by default. Value stays private until you join ranks."
        ) {
            VStack(spacing: 0) {
                toggleRow("Join leaderboard", isOn: $optIn)
                    .onChange(of: optIn) { _, _ in persistPrivacy() }
                Divider().background(HumidorTheme.hairline)
                toggleRow("Appear as anonymous", isOn: $anonymized)
                    .disabled(!optIn)
                    .opacity(optIn ? 1 : 0.45)
                    .onChange(of: anonymized) { _, _ in persistPrivacy() }
            }
            .padding(.horizontal, 4)
        }
    }

    private var valuationSection: some View {
        profileBlock(
            title: "Valuation",
            footer: "Switch market vs cost on Worth."
        ) {
            VStack(alignment: .leading, spacing: 12) {
                metaRow("Current basis", value: appState.valuationBasis.displayName)

                Button {
                    HumidorHaptics.light()
                    appState.selectedTab = .worth
                } label: {
                    Text("Open Worth")
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.brass)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)

                Button("Refresh market prices") {
                    HumidorHaptics.light()
                    Task { await appState.refreshPrices(modelContext: modelContext) }
                }
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.brass)
                .frame(minHeight: 44)
            }
        }
    }

    private var collectionSection: some View {
        profileBlock(title: "Collection") {
            VStack(spacing: 12) {
                Button {
                    appState.selectedTab = .cabinet
                } label: {
                    metaRow("Humidors", value: "\(humidors.count)")
                }
                .buttonStyle(.plain)

                metaRow("Sticks", value: "\(appState.stickCount(humidors: humidors))")
                metaRow(
                    "Worth",
                    value: MoneyFormat.dollars(appState.portfolioValueCents(humidors: humidors))
                )

                NavigationLink {
                    PairingsView()
                } label: {
                    metaRow("Pairings", value: "CHC bar")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("Save profile") {
                HumidorHaptics.light()
                save()
            }
            .buttonStyle(BrassButtonStyle())

            if saved {
                Text("Saved")
                    .font(HumidorFont.body(.subheadline))
                    .foregroundStyle(HumidorTheme.success)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .task(id: saved) {
                        guard saved else { return }
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        withAnimation(HumidorMotion.appear) { saved = false }
                    }
            }

            Button("Sign out", role: .destructive) {
                confirmSignOut = true
            }
            .font(HumidorFont.body(.subheadline, weight: .medium))
            .foregroundStyle(HumidorTheme.danger)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .padding(.vertical, 4)
        }
    }

    private var aboutSection: some View {
        profileBlock(title: "About") {
            VStack(alignment: .leading, spacing: 12) {
                metaRow("Mode", value: AppConfig.shared.isDemoMode ? "Demo" : "Live")
                metaRow("Visual ID", value: VisualFingerprintService().modelAvailabilityMessage)
                Text("Cuban catalog entries may appear for valuation only. No purchase links in the US build.")
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
                Button("Replay welcome tour") {
                    HumidorHaptics.light()
                    showWelcomeTour = true
                }
                .font(HumidorFont.body(.subheadline, weight: .medium))
                .foregroundStyle(HumidorTheme.brass)
                .frame(minHeight: 44)
            }
        }
    }

    private func profileBlock<Content: View>(
        title: String,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: HumidorTheme.groupGap) {
            SectionHeader(title: title)
            content()
            if let footer {
                Text(footer)
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(HumidorTheme.muted)
            }
        }
        .padding(HumidorTheme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HumidorCardBackground(radius: HumidorTheme.panelRadius))
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.ash)
        }
        .tint(HumidorTheme.brass)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
    }

    private func metaRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(HumidorFont.body(.subheadline))
                .foregroundStyle(HumidorTheme.mist)
            Spacer()
            Text(value)
                .font(HumidorFont.mono(.subheadline))
                .foregroundStyle(HumidorTheme.ash)
                .monospacedDigit()
        }
    }

    private func persistPrivacy() {
        var profile = auth.profile ?? Profile(displayName: displayName.isEmpty ? "Collector" : displayName)
        profile.leaderboardOptIn = optIn
        profile.showAnonymizedRank = anonymized
        auth.updateProfile(profile)
        saveProfileEntity(profile)
        Task {
            await appState.sync.pushProfile(profile)
            if optIn {
                await LeaderboardService.shared.publishSnapshot(
                    userId: profile.id,
                    displayName: anonymized ? "Anonymous Collector" : profile.displayName,
                    totalValueCents: appState.portfolioValueCents(humidors: humidors),
                    stickCount: appState.stickCount(humidors: humidors),
                    optIn: true,
                    anonymized: anonymized
                )
            }
        }
    }

    private func saveProfileEntity(_ profile: Profile) {
        let descriptor = FetchDescriptor<ProfileEntity>()
        if let existing = try? modelContext.fetch(descriptor).first(where: { $0.id == profile.id }) {
            existing.displayName = profile.displayName
            existing.avatarURL = profile.avatarURL
            existing.leaderboardOptIn = profile.leaderboardOptIn
            existing.showAnonymizedRank = profile.showAnonymizedRank
            existing.city = profile.city
        } else {
            modelContext.insert(ProfileEntity(from: profile))
        }
        try? modelContext.save()
    }

    private func save() {
        var profile = auth.profile ?? Profile(displayName: displayName)
        profile.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.city = city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : city
        profile.leaderboardOptIn = optIn
        profile.showAnonymizedRank = anonymized
        auth.updateProfile(profile)

        saveProfileEntity(profile)

        Task {
            await appState.sync.pushProfile(profile)
            if optIn {
                await LeaderboardService.shared.publishSnapshot(
                    userId: profile.id,
                    displayName: anonymized ? "Anonymous Collector" : profile.displayName,
                    totalValueCents: appState.portfolioValueCents(humidors: humidors),
                    stickCount: appState.stickCount(humidors: humidors),
                    optIn: true,
                    anonymized: anonymized
                )
            }
        }
        withAnimation(HumidorMotion.appear) {
            saved = true
        }
    }
}
