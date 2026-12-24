import SwiftUI
import SwiftData

struct MainTabView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \HumidorEntity.createdAt) private var humidors: [HumidorEntity]
    @StateObject private var notebook = CHCNotebookStore.shared

    var body: some View {
        CHCShellView(store: notebook)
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
        }) {
            AddCigarFlowView(presentedAsSheet: true)
                .environmentObject(appState)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(HumidorTheme.panelRadius + 8)
        }
    }
}
