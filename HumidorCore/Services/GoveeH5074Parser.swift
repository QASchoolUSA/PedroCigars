import Foundation

/// Parsed climate sample from a Govee H5074-class BLE advertisement.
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

/// Decodes Govee H5074 / H5100-style manufacturer payloads.
///
/// H5074 manufacturer data (after company id `0xEC88`) is typically:
/// `[0x00, temp_lo, temp_hi, hum_lo, hum_hi, battery]` where temp/hum are
/// little-endian signed/unsigned int16 scaled by 100.
public enum GoveeH5074Parser {
    public static let companyIdentifier: UInt16 = 0xEC88
    public static let supportedNamePrefixes = ["GVH5074", "Govee_H5074", "B5074", "GVH5100", "Govee_H5100"]

    public static func isSupportedDeviceName(_ name: String?) -> Bool {
        guard let name, !name.isEmpty else { return false }
        return supportedNamePrefixes.contains { name.hasPrefix($0) }
    }

    public static func parseManufacturerData(_ data: Data) -> GoveeClimateSample? {
        guard data.count >= 7 else { return nil }

        let company = UInt16(data[0]) | (UInt16(data[1]) << 8)
        guard company == companyIdentifier else { return nil }

        // H5074 / H5100 style: skip 1 padding/status byte after company id.
        if data.count >= 8 {
            let tempRaw = Int16(bitPattern: UInt16(data[3]) | (UInt16(data[4]) << 8))
            let humRaw = UInt16(data[5]) | (UInt16(data[6]) << 8)
            let battery = Int(data[7])
            let tempC = Double(tempRaw) / 100.0
            let humidity = Double(humRaw) / 100.0
            if isPlausible(tempC: tempC, humidity: humidity) {
                return GoveeClimateSample(
                    temperatureC: tempC,
                    humidityPercent: humidity,
                    batteryPercent: (0...100).contains(battery) ? battery : nil
                )
            }
        }

        // Fallback: H5075 packed integer style in 3 bytes + battery.
        if data.count >= 6 {
            if let packed = parseH5075Packed(Data(data[2..<min(data.count, 6)])) {
                return packed
            }
        }

        return nil
    }

    /// Some advertisers put payload without repeating company bytes in the slice we receive.
    public static func parsePayloadBytes(_ data: Data) -> GoveeClimateSample? {
        if let sample = parseManufacturerData(data) {
            return sample
        }
        // Try assuming company id already stripped: [pad, tLo, tHi, hLo, hHi, bat]
        guard data.count >= 6 else { return nil }
        let tempRaw = Int16(bitPattern: UInt16(data[1]) | (UInt16(data[2]) << 8))
        let humRaw = UInt16(data[3]) | (UInt16(data[4]) << 8)
        let battery = Int(data[5])
        let tempC = Double(tempRaw) / 100.0
        let humidity = Double(humRaw) / 100.0
        guard isPlausible(tempC: tempC, humidity: humidity) else { return nil }
        return GoveeClimateSample(
            temperatureC: tempC,
            humidityPercent: humidity,
            batteryPercent: (0...100).contains(battery) ? battery : nil
        )
    }

    private static func parseH5075Packed(_ data: Data) -> GoveeClimateSample? {
        guard data.count >= 4 else { return nil }
        var value = (Int(data[0]) << 16) | (Int(data[1]) << 8) | Int(data[2])
        let negative = value & 0x800000 != 0
        if negative { value &= ~0x800000 }
        let tempC = Double(value) / 10000.0 * (negative ? -1 : 1)
        let humidity = Double(value % 1000) / 10.0
        let battery = data.count > 3 ? Int(data[3]) : nil
        guard isPlausible(tempC: tempC, humidity: humidity) else { return nil }
        return GoveeClimateSample(
            temperatureC: tempC,
            humidityPercent: humidity,
            batteryPercent: battery.flatMap { (0...100).contains($0) ? $0 : nil }
        )
    }

    private static func isPlausible(tempC: Double, humidity: Double) -> Bool {
        (-40...60).contains(tempC) && (0...100).contains(humidity)
    }
}
