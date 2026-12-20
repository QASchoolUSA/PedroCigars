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

    public init(
        peripheralId: String,
        name: String,
        rssi: Int,
        sample: GoveeClimateSample? = nil,
        lastSeen: Date = .now
    ) {
        self.peripheralId = peripheralId
        self.name = name
        self.rssi = rssi
        self.sample = sample
        self.lastSeen = lastSeen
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

/// Scans for Govee H5074/H5100 advertisements and publishes climate samples.
@MainActor
public final class GoveeBLEClimateService: NSObject, ObservableObject {
    public enum AuthorizationState: Equatable {
        case unknown
        case poweredOff
        case unauthorized
        case ready
        case unsupported
    }

    @Published public private(set) var authorization: AuthorizationState = .unknown
    @Published public private(set) var isScanning = false
    @Published public private(set) var discovered: [DiscoveredGoveeSensor] = []
    @Published public private(set) var latestByPeripheral: [String: LinkedClimateUpdate] = [:]
    @Published public var statusMessage: String?

    private var central: CBCentralManager!
    private var peripheralsById: [String: CBPeripheral] = [:]
    private var watchedIds: Set<String> = []
    private var shouldScan = false

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil, options: [
            CBCentralManagerOptionShowPowerAlertKey: true
        ])
    }

    public func watch(peripheralIds: [String]) {
        watchedIds = Set(peripheralIds)
        if authorization == .ready, !watchedIds.isEmpty {
            startScanning(pairingMode: false)
        }
    }

    public func startScanning(pairingMode: Bool) {
        shouldScan = true
        discovered = pairingMode ? [] : discovered
        statusMessage = nil
        guard authorization == .ready else {
            statusMessage = bluetoothHint
            return
        }
        guard !isScanning else { return }
        isScanning = true
        // Scan broadly; filter in didDiscover. Service UUID filtering misses many Govee ads.
        central.scanForPeripherals(withServices: nil, options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: true
        ])
    }

    public func stopScanning() {
        shouldScan = false
        if isScanning {
            central.stopScan()
            isScanning = false
        }
    }

    public func reading(for peripheralId: String?) -> LinkedClimateUpdate? {
        guard let peripheralId else { return nil }
        return latestByPeripheral[peripheralId]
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

    private func upsertDiscovery(
        peripheral: CBPeripheral,
        name: String,
        rssi: Int,
        sample: GoveeClimateSample?
    ) {
        let id = peripheral.identifier.uuidString
        peripheralsById[id] = peripheral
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
        } else if GoveeH5074Parser.isSupportedDeviceName(name) || sample != nil {
            discovered.append(
                DiscoveredGoveeSensor(
                    peripheralId: id,
                    name: name,
                    rssi: rssi,
                    sample: sample
                )
            )
            discovered.sort { $0.rssi > $1.rssi }
        }
    }
}

extension GoveeBLEClimateService: CBCentralManagerDelegate {
    public nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            switch central.state {
            case .poweredOn:
                authorization = .ready
                statusMessage = nil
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
                statusMessage = bluetoothHint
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

        var sample: GoveeClimateSample?
        if let mfg = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data {
            sample = GoveeH5074Parser.parseManufacturerData(mfg)
                ?? GoveeH5074Parser.parsePayloadBytes(mfg)
        }

        let supportedName = GoveeH5074Parser.isSupportedDeviceName(localName)
        let id = peripheral.identifier.uuidString

        Task { @MainActor in
            let isWatched = watchedIds.contains(id)
            guard supportedName || sample != nil || isWatched else { return }
            let displayName = localName.isEmpty ? "Govee Sensor" : localName
            upsertDiscovery(peripheral: peripheral, name: displayName, rssi: rssi, sample: sample)
        }
    }
}
