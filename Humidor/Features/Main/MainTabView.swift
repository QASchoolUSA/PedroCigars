import SwiftUI
import SwiftData

struct MainTabView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \HumidorEntity.createdAt) private var humidors: [HumidorEntity]
    @State private var lastContentTab: AppTab = .cabinet

    var body: some View {
        TabView(selection: tabSelection) {
            CabinetView()
                .tabItem { Label("Cabinet", systemImage: "cabinet.fill") }
                .tag(AppTab.cabinet)

            WorthView()
                .tabItem { Label("Worth", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.worth)

            // Native center tab — opens Add as a sheet (no floating overlay / extra hit zone).
            Color.clear
                .tabItem { Label("Add", systemImage: "plus.circle.fill") }
                .tag(AppTab.add)

            RanksView()
                .tabItem { Label("Ranks", systemImage: "list.number") }
                .tag(AppTab.ranks)

            ProfileView()
                .tabItem { Label("You", systemImage: "person.crop.circle") }
                .tag(AppTab.you)
        }
        .tint(HumidorTheme.brass)
        .humidorTabBarChrome()
        .sensoryFeedback(.selection, trigger: lastContentTab)
        .onAppear {
            appState.refreshBLEWatchList(from: humidors)
            appState.applyBLEUpdates(to: humidors, modelContext: modelContext)
        }
        .onChange(of: appState.bleClimate.latestByPeripheral) { _, _ in
            appState.applyBLEUpdates(to: humidors, modelContext: modelContext)
        }
        .onChange(of: humidors.map(\.sensorPeripheralId)) { _, _ in
            appState.refreshBLEWatchList(from: humidors)
        }
        .sheet(isPresented: $appState.showAddSheet, onDismiss: {
            appState.addPreferredHumidorId = nil
            if appState.selectedTab == .add {
                appState.selectedTab = lastContentTab
            }
        }) {
            AddCigarFlowView(presentedAsSheet: true)
                .environmentObject(appState)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(HumidorTheme.panelRadius + 8)
        }
    }

    /// Intercepts `.add` so the tab never stays selected on a blank root.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { appState.selectedTab == .add ? lastContentTab : appState.selectedTab },
            set: { newValue in
                if newValue == .add {
                    appState.openAdd()
                    return
                }
                lastContentTab = newValue
                appState.selectedTab = newValue
            }
        )
    }
}
