import Foundation
import CoreBluetooth
import Combine

public struct DiscoveredGoveeSensor: Identifiable, Hashable, Sendable {
    public var id: String { peripheralId }
    public var peripheralId: String
    public var name: String
    public var rssi: Int
    public var sample: GoveeClimateSample?
    public var lastSeen: Date
    public var isSimulated: Bool

    public init(
        peripheralId: String,
        name: String,
        rssi: Int,
        sample: GoveeClimateSample? = nil,
        lastSeen: Date = .now,
        isSimulated: Bool = false
    ) {
        self.peripheralId = peripheralId
        self.name = name
        self.rssi = rssi
        self.sample = sample
        self.lastSeen = lastSeen
        self.isSimulated = isSimulated
    }
}

public struct LinkedClimateUpdate: Equatable, Hashable, Sendable {
    public var peripheralId: String
    public var sample: GoveeClimateSample
    public var rssi: Int
    public var date: Date

    public init(peripheralId: String, sample: GoveeClimateSample, rssi: Int, date: Date = .now) {
        self.peripheralId = peripheralId
        self.sample = sample
        self.rssi = rssi
        self.date = date
    }
}

/// Scans for Govee hygrometer advertisements and publishes climate samples.
@MainActor
public final class GoveeBLEClimateService: NSObject, ObservableObject {
    public enum AuthorizationState: Equatable {
        case unknown
        case poweredOff
        case unauthorized
        case ready
        case unsupported
    }

    /// Stable id used only on the simulator so climate UI can be exercised without hardware.
    public static let simulatorPeripheralId = "A1B2C3D4-E5F6-7890-ABCD-EF1234567890"

    @Published public private(set) var authorization: AuthorizationState = .unknown
    @Published public private(set) var isScanning = false
    @Published public private(set) var discovered: [DiscoveredGoveeSensor] = []
    @Published public private(set) var latestByPeripheral: [String: LinkedClimateUpdate] = [:]
    @Published public var statusMessage: String?

    private var central: CBCentralManager!
    private var peripheralsById: [String: CBPeripheral] = [:]
    private var watchedIds: Set<String> = []
    private var shouldScan = false
    private var simulatorTimer: Timer?
    private var simulatorTick = 0

    private let goveeServiceUUIDs: [CBUUID] = [
        CBUUID(string: "EC88"),
        CBUUID(string: "0000EC88-0000-1000-8000-00805F9B34FB")
    ]

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil, options: [
            CBCentralManagerOptionShowPowerAlertKey: true
        ])
    }

    public func watch(peripheralIds: [String]) {
        watchedIds = Set(peripheralIds.map(GoveeH5074Parser.normalizedPeripheralId))
        if authorization == .ready, !watchedIds.isEmpty {
            startScanning(pairingMode: false)
        } else if authorization == .unsupported {
            startSimulatorFeedIfNeeded()
        }
    }

    public func startScanning(pairingMode: Bool) {
        shouldScan = true
        if pairingMode {
            discovered = discovered.filter(\.isSimulated)
        }
        statusMessage = nil
        if authorization == .unsupported {
            startSimulatorFeedIfNeeded()
            isScanning = true
            return
        }
        guard authorization == .ready else {
            statusMessage = bluetoothHint
            return
        }
        retrieveAlreadyConnectedSensors()
        guard !isScanning else { return }
        isScanning = true
        // Scan broadly; service UUID filters miss many Govee advertisements.
        central.scanForPeripherals(withServices: nil, options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: true
        ])
    }

    public func stopScanning() {
        shouldScan = false
        if isScanning, authorization == .ready {
            central.stopScan()
        }
        isScanning = false
        if watchedIds.isEmpty {
            stopSimulatorFeed()
        }
    }

    public func reading(for peripheralId: String?) -> LinkedClimateUpdate? {
        guard let peripheralId else { return nil }
        return latestByPeripheral[GoveeH5074Parser.normalizedPeripheralId(peripheralId)]
    }

    private var bluetoothHint: String {
        switch authorization {
        case .poweredOff: return "Turn on Bluetooth to find your sensor."
        case .unauthorized: return "Allow Bluetooth access for Humidor in Settings."
        case .unsupported: return "This device does not support Bluetooth LE."
        case .unknown: return "Waiting for Bluetooth…"
        case .ready: return ""
        }
    }

    private func retrieveAlreadyConnectedSensors() {
        let connected = central.retrieveConnectedPeripherals(withServices: goveeServiceUUIDs)
        for peripheral in connected {
            let name = peripheral.name ?? "Govee Sensor"
            upsertDiscovery(
                peripheralId: peripheral.identifier.uuidString,
                name: name,
                rssi: -50,
                sample: latestByPeripheral[GoveeH5074Parser.normalizedPeripheralId(peripheral.identifier.uuidString)]?.sample,
                peripheral: peripheral
            )
        }
    }

    private func upsertDiscovery(
        peripheralId: String,
        name: String,
        rssi: Int,
        sample: GoveeClimateSample?,
        peripheral: CBPeripheral? = nil,
        isSimulated: Bool = false
    ) {
        let id = GoveeH5074Parser.normalizedPeripheralId(peripheralId)
        if let peripheral {
            peripheralsById[id] = peripheral
        }
        if let sample {
            latestByPeripheral[id] = LinkedClimateUpdate(
                peripheralId: id,
                sample: sample,
                rssi: rssi
            )
        }

        if let index = discovered.firstIndex(where: { $0.peripheralId == id }) {
            var item = discovered[index]
            item.name = name
            item.rssi = rssi
            item.lastSeen = .now
            if let sample { item.sample = sample }
            discovered[index] = item
        } else if isSimulated || GoveeH5074Parser.isSupportedDeviceName(name) || sample != nil || watchedIds.contains(id) {
            discovered.append(
                DiscoveredGoveeSensor(
                    peripheralId: id,
                    name: name,
                    rssi: rssi,
                    sample: sample,
                    isSimulated: isSimulated
                )
            )
            discovered.sort { $0.rssi > $1.rssi }
        }
    }

    // MARK: - Simulator feed

    private func startSimulatorFeedIfNeeded() {
        #if targetEnvironment(simulator)
        authorization = .unsupported
        statusMessage = "Simulator has no Bluetooth radio. Showing a simulated Govee H5075 so climate can be linked and displayed."
        publishSimulatorSample()
        guard simulatorTimer == nil else { return }
        simulatorTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.publishSimulatorSample()
            }
        }
        #endif
    }

    private func stopSimulatorFeed() {
        simulatorTimer?.invalidate()
        simulatorTimer = nil
    }

    private func publishSimulatorSample() {
        #if targetEnvironment(simulator)
        simulatorTick += 1
        let humidity = 68.0 + Double(simulatorTick % 5) * 0.4
        let tempC = 20.4 + Double(simulatorTick % 3) * 0.2
        let sample = GoveeClimateSample(
            temperatureC: tempC,
            humidityPercent: humidity,
            batteryPercent: 86
        )
        upsertDiscovery(
            peripheralId: Self.simulatorPeripheralId,
            name: "GVH5075_SIM",
            rssi: -48,
            sample: sample,
            isSimulated: true
        )
        isScanning = shouldScan || !watchedIds.isEmpty
        #endif
    }
}

extension GoveeBLEClimateService: CBCentralManagerDelegate {
    public nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            switch central.state {
            case .poweredOn:
                authorization = .ready
                statusMessage = nil
                retrieveAlreadyConnectedSensors()
                if shouldScan || !watchedIds.isEmpty {
                    startScanning(pairingMode: shouldScan && discovered.isEmpty)
                }
            case .poweredOff:
                authorization = .poweredOff
                isScanning = false
                statusMessage = bluetoothHint
            case .unauthorized:
                authorization = .unauthorized
                isScanning = false
                statusMessage = bluetoothHint
            case .unsupported:
                authorization = .unsupported
                isScanning = false
                startSimulatorFeedIfNeeded()
                if statusMessage == nil || statusMessage?.isEmpty == true {
                    statusMessage = bluetoothHint
                }
            default:
                authorization = .unknown
            }
        }
    }

    public nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let localName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? peripheral.name
            ?? ""
        let rssi = RSSI.intValue
        guard rssi > -100 else { return }

        let manufacturer = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        var servicePayload: Data?
        if let serviceMap = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            servicePayload = serviceMap[CBUUID(string: "EC88")]
                ?? serviceMap[CBUUID(string: "0000EC88-0000-1000-8000-00805F9B34FB")]
        }
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let advertisesGoveeService = serviceUUIDs.contains(CBUUID(string: "EC88"))
            || servicePayload != nil

        let sample = GoveeH5074Parser.parseAdvertisement(
            manufacturerData: manufacturer,
            serviceData: servicePayload,
            deviceName: localName
        )

        let supportedName = GoveeH5074Parser.isSupportedDeviceName(localName)
        let id = peripheral.identifier.uuidString

        Task { @MainActor in
            let normalized = GoveeH5074Parser.normalizedPeripheralId(id)
            let isWatched = watchedIds.contains(normalized)
            guard supportedName || sample != nil || isWatched || advertisesGoveeService else { return }
            let displayName = localName.isEmpty ? "Govee Sensor" : localName
            upsertDiscovery(
                peripheralId: id,
                name: displayName,
                rssi: rssi,
                sample: sample,
                peripheral: peripheral
            )
        }
    }
}
