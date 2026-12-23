import Foundation

/// Parsed climate sample from a Govee hygrometer advertisement.
public struct GoveeClimateSample: Hashable, Sendable {
    public var temperatureC: Double
    public var humidityPercent: Double
    public var batteryPercent: Int?

    public var temperatureF: Double {
        temperatureC * 9.0 / 5.0 + 32.0
    }

    public init(temperatureC: Double, humidityPercent: Double, batteryPercent: Int? = nil) {
        self.temperatureC = temperatureC
        self.humidityPercent = humidityPercent
        self.batteryPercent = batteryPercent
    }
}

/// Decodes Govee thermo-hygrometer BLE payloads.
///
/// Core Bluetooth manufacturer data includes the 16-bit company id in the first
/// two bytes (little-endian). Common ids are `0xEC88` and `0x8801`.
///
/// Payload layouts after the company id (or in `0xEC88` service data):
/// - H5074: `[pad, temp_le_i16, hum_le_u16, battery]` scaled by 100
/// - H5075 / H5072: `[pad, packed_3, battery]` where packed encodes temp+RH
/// - H5100-class: `[b0, b1, packed_3, battery, …]`
public enum GoveeH5074Parser {
    public static let companyIdentifiers: Set<UInt16> = [0xEC88, 0x8801]
    public static let companyIdentifier: UInt16 = 0xEC88

    public static let supportedNameTokens = [
        "GOVEE", "GVH", "GV5", "IHOMENT", "INTELLI", "B5178",
        "H5051", "H5052", "H5071", "H5072", "H5074", "H5075",
        "H5100", "H5101", "H5102", "H5103", "H5104", "H5105", "H5108",
        "H5110", "H5112", "H5174", "H5177", "H5178", "H5179"
    ]

    public static func isSupportedDeviceName(_ name: String?) -> Bool {
        guard let name, !name.isEmpty else { return false }
        let folded = name.uppercased()
        return supportedNameTokens.contains { folded.contains($0) }
    }

    public static func normalizedPeripheralId(_ id: String) -> String {
        id.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    /// Parse Core Bluetooth manufacturer data (company id included).
    public static func parseManufacturerData(_ data: Data, deviceName: String? = nil) -> GoveeClimateSample? {
        guard data.count >= 4 else { return nil }
        let company = uint16LE(data, 0)
        if companyIdentifiers.contains(company) {
            if let sample = parsePayload(Data(data.dropFirst(2)), deviceName: deviceName) {
                return sample
            }
        }
        // Some stacks already stripped the company id.
        return parsePayload(data, deviceName: deviceName)
    }

    /// Service data advertised under UUID 0xEC88, usually without a company id.
    public static func parseServiceData(_ data: Data, deviceName: String? = nil) -> GoveeClimateSample? {
        parsePayload(data, deviceName: deviceName)
            ?? parseManufacturerData(data, deviceName: deviceName)
    }

    /// Kept for older call sites that only had a raw manufacturer blob.
    public static func parsePayloadBytes(_ data: Data) -> GoveeClimateSample? {
        parseManufacturerData(data) ?? parsePayload(data, deviceName: nil)
    }

    public static func parseAdvertisement(
        manufacturerData: Data?,
        serviceData: Data?,
        deviceName: String?
    ) -> GoveeClimateSample? {
        if let manufacturerData,
           let sample = parseManufacturerData(manufacturerData, deviceName: deviceName) {
            return sample
        }
        if let serviceData,
           let sample = parseServiceData(serviceData, deviceName: deviceName) {
            return sample
        }
        return nil
    }

    // MARK: - Payload

    static func parsePayload(_ payload: Data, deviceName: String?) -> GoveeClimateSample? {
        guard payload.count >= 5 else { return nil }
        let name = deviceName?.uppercased() ?? ""

        if prefersH5074Layout(name), let sample = parseH5074(payload) {
            return sample
        }
        if prefersH5100Layout(name), let sample = parsePacked(payload, offset: 2) {
            return sample
        }
        if prefersH5075Layout(name), let sample = parsePacked(payload, offset: 1) {
            return sample
        }

        switch payload.count {
        case 5, 6:
            if let sample = parsePacked(payload, offset: 1) { return sample }
            if payload.count >= 6, let sample = parseH5074(payload) { return sample }
            return parsePacked(payload, offset: 2)
        case 7:
            if let sample = parseH5074(payload) { return sample }
            return parsePacked(payload, offset: 1)
        default:
            if payload.count >= 8, let sample = parsePacked(payload, offset: 2) { return sample }
            if let sample = parseH5074(payload) { return sample }
            return parsePacked(payload, offset: 1)
        }
    }

    private static func prefersH5074Layout(_ name: String) -> Bool {
        ["H5074", "H5051", "H5052", "H5071", "B5074"].contains { name.contains($0) }
    }

    private static func prefersH5075Layout(_ name: String) -> Bool {
        ["H5075", "H5072", "H5129"].contains { name.contains($0) }
    }

    private static func prefersH5100Layout(_ name: String) -> Bool {
        ["H5100", "H5101", "H5102", "H5103", "H5104", "H5105", "H5108",
         "H5110", "H5174", "H5177", "H5179", "GV5179"].contains { name.contains($0) }
    }

    /// H5074-style little-endian ints after a pad byte.
    private static func parseH5074(_ payload: Data) -> GoveeClimateSample? {
        guard payload.count >= 6 else { return nil }
        let tempRaw = int16LE(payload, 1)
        let humRaw = uint16LE(payload, 3)
        let battery = payload.count > 5 ? Int(payload[5]) : nil
        let tempC = Double(tempRaw) / 100.0
        let humidity = Double(humRaw) / 100.0
        guard isPlausible(tempC: tempC, humidity: humidity) else { return nil }
        return GoveeClimateSample(
            temperatureC: tempC,
            humidityPercent: humidity,
            batteryPercent: battery.flatMap { (0...100).contains($0) ? $0 : nil }
        )
    }

    /// Packed 24-bit temperature + humidity used by H5075 / H5100-class sensors.
    private static func parsePacked(_ payload: Data, offset: Int) -> GoveeClimateSample? {
        guard payload.count >= offset + 3 else { return nil }
        let b0 = Int(payload[offset])
        let b1 = Int(payload[offset + 1])
        let b2 = Int(payload[offset + 2])
        var value = (b0 << 16) | (b1 << 8) | b2
        let negative = value & 0x800000 != 0
        if negative { value &= 0x7FFFFF }
        let tempC = Double(value / 1000) / 10.0 * (negative ? -1 : 1)
        let humidity = Double(value % 1000) / 10.0
        let batteryIndex = offset + 3
        let battery: Int? = {
            guard payload.count > batteryIndex else { return nil }
            let raw = Int(payload[batteryIndex] & 0x7F)
            return (0...100).contains(raw) ? raw : nil
        }()
        guard isPlausible(tempC: tempC, humidity: humidity) else { return nil }
        return GoveeClimateSample(
            temperatureC: tempC,
            humidityPercent: humidity,
            batteryPercent: battery
        )
    }

    private static func isPlausible(tempC: Double, humidity: Double) -> Bool {
        (-40...70).contains(tempC) && (0...100).contains(humidity)
    }

    private static func uint16LE(_ data: Data, _ index: Int) -> UInt16 {
        UInt16(data[index]) | (UInt16(data[index + 1]) << 8)
    }

    private static func int16LE(_ data: Data, _ index: Int) -> Int16 {
        Int16(bitPattern: uint16LE(data, index))
    }
}
