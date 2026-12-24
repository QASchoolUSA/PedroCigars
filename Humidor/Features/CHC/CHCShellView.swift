import SwiftUI

struct CHCShellView: View {
    @ObservedObject var store: CHCNotebookStore
    @State private var tab: CHCTab = .home
    @State private var pairDirection: CHCInventoryKind = .cigars
    @State private var pairChosen = ""
    @State private var journalDraft: CHCJournalDraft?
    @State private var toast: String?

    private var english: Bool { store.isEnglish }

    var body: some View {
        TabView(selection: $tab) {
            homeTab
            humidorTab
            pairTab
            journalTab
            moreTab
        }
        .chcBottomTabBar()
        .tint(CHCTheme.gold)
        .humidorTabBarChrome()
        .environmentObject(store)
        .sheet(item: $journalDraft) { draft in
            CHCJournalEditor(store: store, draft: draft) {
                journalDraft = nil
                tab = .journal
                showToast(CHCCopy.t("Evaluación guardada", "Evaluation saved", english: english))
            } onCancel: {
                journalDraft = nil
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(CHCTheme.text)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(CHCTheme.navActive)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(CHCTheme.gold, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.bottom, 72)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }

    private var homeTab: some View {
        NavigationStack {
            screenScroll {
                CHCHomeScreen(
                    store: store,
                    onFindPairing: { tab = .pair },
                    onBrowseArchive: { tab = .more },
                    onNewEvaluation: { journalDraft = CHCJournalDraft() }
                )
            }
            .navigationTitle(CHCCopy.t("Inicio", "Home", english: english))
            .navigationBarTitleDisplayMode(.large)
            .toolbar { languageMenu }
            .chcNavigationChrome()
        }
        .tabItem { tabLabel(.home) }
        .tag(CHCTab.home)
    }

    private var humidorTab: some View {
        NavigationStack {
            screenScroll {
                CHCInventoryScreen(store: store, kind: .cigars, onPair: startPair)
            }
            .navigationTitle(CHCCopy.t("Mi humidor", "My humidor", english: english))
            .navigationBarTitleDisplayMode(.large)
            .toolbar { languageMenu }
            .chcNavigationChrome()
        }
        .tabItem { tabLabel(.humidor) }
        .tag(CHCTab.humidor)
    }

    private var pairTab: some View {
        NavigationStack {
            screenScroll {
                CHCPairScreen(
                    store: store,
                    direction: $pairDirection,
                    chosen: $pairChosen,
                    onEvaluate: { cigar, drink in
                        journalDraft = CHCJournalDraft(cigar: cigar, drink: drink)
                    }
                )
            }
            .navigationTitle(CHCCopy.t("Maridajes", "Pairings", english: english))
            .navigationBarTitleDisplayMode(.large)
            .toolbar { languageMenu }
            .chcNavigationChrome()
        }
        .tabItem { tabLabel(.pair) }
        .tag(CHCTab.pair)
    }

    private var journalTab: some View {
        NavigationStack {
            screenScroll {
                CHCJournalScreen(store: store) { draft in
                    journalDraft = draft
                }
            }
            .navigationTitle(CHCCopy.t("Diario", "Journal", english: english))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                languageMenu
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        journalDraft = CHCJournalDraft()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(CHCCopy.t("Nueva evaluación", "New evaluation", english: english))
                }
            }
            .chcNavigationChrome()
        }
        .tabItem { tabLabel(.journal) }
        .tag(CHCTab.journal)
    }

    private var moreTab: some View {
        NavigationStack {
            CHCMoreScreen(
                store: store,
                onToast: showToast,
                onLogArchive: { record in
                    journalDraft = CHCJournalDraft(
                        cigar: record.cigar,
                        drink: record.drink,
                        format: record.format ?? ""
                    )
                },
                onPair: startPair
            )
                .navigationTitle(CHCCopy.t("Más", "More", english: english))
                .navigationBarTitleDisplayMode(.large)
                .toolbar { languageMenu }
                .chcNavigationChrome()
        }
        .tabItem { tabLabel(.more) }
        .tag(CHCTab.more)
    }

    @ToolbarContentBuilder
    private var languageMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button("English") { store.setLanguage("en") }
                Button("Español") { store.setLanguage("es") }
            } label: {
                Image(systemName: "globe")
            }
            .accessibilityLabel(CHCCopy.t("Idioma", "Language", english: english))
        }
    }

    private func tabLabel(_ item: CHCTab) -> some View {
        Label(item.label(english: english), systemImage: tab == item ? item.selectedIcon : item.icon)
    }

    private func screenScroll<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content()
                Text(CHCCopy.t("Mi colección personal", "My personal collection", english: english))
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
                    .frame(maxWidth: .infinity)
                Text(CHCCopy.t("Cuaderno personal privado", "Private personal notebook", english: english))
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
                    .frame(maxWidth: .infinity)
                Text("© CHC Cigarros Humos & Cenizas · Since 1991 · All rights reserved. \(CHCCopy.t("Solo adultos.", "Adults only.", english: english))")
                    .font(HumidorFont.body(.caption))
                    .foregroundStyle(CHCTheme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(CHCTheme.bg.ignoresSafeArea())
    }

    private func startPair(_ kind: CHCInventoryKind, _ id: String) {
        pairDirection = kind
        pairChosen = id
        tab = .pair
    }

    private func showToast(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toast == message { toast = nil }
        }
    }
}

private extension View {
    /// Keep the tab bar on the bottom edge. iPadOS 18 and later otherwise floats
    /// a plain `TabView` at the top of a regular-width window.
    @ViewBuilder
    func chcBottomTabBar() -> some View {
        if #available(iOS 18.0, *) {
            tabViewStyle(.tabBarOnly)
        } else {
            self
        }
    }
}

struct CHCJournalDraft: Identifiable {
    var id = UUID()
    var entryID: String?
    var cigar = ""
    var drink = ""
    var format = ""
}
