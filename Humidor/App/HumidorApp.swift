import SwiftUI
import SwiftData

@main
struct HumidorApp: App {
    @StateObject private var auth = AuthService()
    @StateObject private var appState = AppState()

    private let container: ModelContainer

    init() {
        let schema = Schema([
            HumidorEntity.self,
            InventoryItemEntity.self,
            AliasEntity.self,
            CachedPriceEntity.self,
            ProfileEntity.self
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: false)
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .task {
                    SmokePlumeMetalResources.prewarm()
                    await auth.bootstrap()
                    await appState.bootstrapPrices(modelContext: container.mainContext)
                }
        }
        .modelContainer(container)
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var prices: [UUID: MarketPrice] = [:]
    @Published var valuationBasis: ValuationBasis = .market
    @Published var selectedTab: AppTab = .cabinet
    /// Add is a raised center action presented as a sheet (not a persistent tab root).
    @Published var showAddSheet = false
    /// Optional humidor pre-selected when opening Add from a detail empty state.
    @Published var addPreferredHumidorId: UUID?
    func celebrateSmoke(displayName: String, detail: String? = nil) {
        SmokeCelebrationPresenter.present(title: displayName, subtitle: detail)
    }

    let identity = CigarIdentityPipeline()
    let sync = SyncService()
    let bleClimate = GoveeBLEClimateService()

    func openAdd(preferredHumidorId: UUID? = nil) {
        addPreferredHumidorId = preferredHumidorId
        showAddSheet = true
        HumidorHaptics.light()
    }

    func closeAdd() {
        showAddSheet = false
        addPreferredHumidorId = nil
    }

    func bootstrapPrices(modelContext: ModelContext) async {
        let service = PriceService.shared
        await service.loadFromSwiftData(modelContext: modelContext)
        prices = await service.priceMap()
        await service.refreshFromRemote(
            baseURL: AppConfig.shared.supabaseURL,
            anonKey: AppConfig.shared.supabaseAnonKey
        )
        prices = await service.priceMap()
        await service.syncToSwiftData(modelContext: modelContext)
    }

    func refreshPrices(modelContext: ModelContext) async {
        let service = PriceService.shared
        await service.refreshFromRemote(
            baseURL: AppConfig.shared.supabaseURL,
            anonKey: AppConfig.shared.supabaseAnonKey
        )
        prices = await service.priceMap()
        await service.syncToSwiftData(modelContext: modelContext)
    }

    func portfolioValueCents(humidors: [HumidorEntity]) -> Int {
        humidors.reduce(0) { partial, humidor in
            switch valuationBasis {
            case .market: return partial + humidor.marketValueCents(prices: prices)
            case .cost: return partial + humidor.costBasisCents()
            }
        }
    }

    func stickCount(humidors: [HumidorEntity]) -> Int {
        humidors.reduce(0) { $0 + $1.stickCount }
    }

    func refreshBLEWatchList(from humidors: [HumidorEntity], stopIfEmpty: Bool = true) {
        let ids = humidors.compactMap(\.sensorPeripheralId).map(GoveeH5074Parser.normalizedPeripheralId)
        bleClimate.watch(peripheralIds: ids)
        // Only scan when at least one humidor has a linked sensor (or pairing sheet starts its own scan).
        if !ids.isEmpty {
            bleClimate.startScanning(pairingMode: false)
        } else if stopIfEmpty {
            bleClimate.stopScanning()
        }
    }

    /// Applies the latest BLE sample onto matching humidors and persists.
    func applyBLEUpdates(to humidors: [HumidorEntity], modelContext: ModelContext) {
        var didChange = false
        for humidor in humidors {
            guard let peripheralId = humidor.sensorPeripheralId,
                  let update = bleClimate.reading(for: peripheralId)
            else { continue }

            let rh = update.sample.humidityPercent
            let tempF = update.sample.temperatureF
            let battery = update.sample.batteryPercent
            if humidor.lastRH != rh
                || humidor.lastTempF != tempF
                || humidor.lastBatteryPercent != battery
                || humidor.lastReadingAt != update.date
            {
                humidor.applyReading(
                    rh: rh,
                    tempF: tempF,
                    batteryPercent: battery,
                    at: update.date
                )
                didChange = true
            }
        }
        if didChange {
            try? modelContext.save()
        }
    }
}

enum AppTab: Hashable {
    case cabinet, add, worth, ranks, you
}
