import XCTest
@testable import PedroCigars

final class HumidorCoreTests: XCTestCase {
    func testH5075PackedAdvertisement() {
        // Company 0xEC88 + pad + packed 0x03215D + battery 100
        let data = Data([0x88, 0xEC, 0x00, 0x03, 0x21, 0x5D, 0x64])
        let sample = GoveeH5074Parser.parseManufacturerData(data, deviceName: "GVH5075_ABCD")
        XCTAssertNotNil(sample)
        XCTAssertEqual(sample?.temperatureC ?? 0, 20.5, accuracy: 0.05)
        XCTAssertEqual(sample?.humidityPercent ?? 0, 14.9, accuracy: 0.05)
        XCTAssertEqual(sample?.batteryPercent, 100)
    }

    func testH5074LittleEndianAdvertisement() {
        // 22.50 C, 65.00% RH, battery 84
        let data = Data([0x88, 0xEC, 0x00, 0xCA, 0x08, 0x64, 0x19, 0x54])
        let sample = GoveeH5074Parser.parseManufacturerData(data, deviceName: "GVH5074_1234")
        XCTAssertNotNil(sample)
        XCTAssertEqual(sample?.temperatureC ?? 0, 22.50, accuracy: 0.01)
        XCTAssertEqual(sample?.humidityPercent ?? 0, 65.00, accuracy: 0.01)
        XCTAssertEqual(sample?.batteryPercent, 84)
    }

    func testH5075NameIsRecognized() {
        XCTAssertTrue(GoveeH5074Parser.isSupportedDeviceName("GVH5075_A1B2"))
        XCTAssertTrue(GoveeH5074Parser.isSupportedDeviceName("Govee_H5075_9999"))
        XCTAssertFalse(GoveeH5074Parser.isSupportedDeviceName("AirPods"))
    }

    func testPadronPairingsIncludeArchiveDrinks() {
        let pairings = CigarPairingService.shared.pairings(
            brand: "Padron",
            line: "1964 Anniversary",
            vitola: "Diplomatico",
            wrapper: "Maduro",
            country: "Nicaragua",
            strength: "Full"
        )
        XCTAssertFalse(pairings.isEmpty)
        XCTAssertTrue(pairings.contains { $0.drink.localizedCaseInsensitiveContains("Dalmore") || $0.drink.localizedCaseInsensitiveContains("Aberlour") || $0.category.localizedCaseInsensitiveContains("Scotch") || $0.category.localizedCaseInsensitiveContains("Malt") })
    }

    func testOpusXPairingsIncludeCognac() {
        let pairings = CigarPairingService.shared.pairings(
            brand: "Arturo Fuente",
            line: "OpusX",
            vitola: "Perfecxion X",
            wrapper: "Dominican",
            country: "Dominican Republic",
            strength: "Full",
            limit: 6
        )
        XCTAssertFalse(pairings.isEmpty, "Expected archive or estimated pairings for Opus X")
        XCTAssertTrue(
            pairings.contains { $0.category == "Cognac" || $0.drink.localizedCaseInsensitiveContains("Remy") || $0.drink.localizedCaseInsensitiveContains("Rémy") || $0.drink.localizedCaseInsensitiveContains("Zacapa") },
            "Got: \(pairings.map { "\($0.drink) [\($0.category)]" }.joined(separator: ", "))"
        )
    }

    func testCHCBarIncludesCognacAndBookPairings() {
        let service = CigarPairingService.shared
        XCTAssertEqual(service.barDrinks.count, 53)
        XCTAssertEqual(service.humidorReferences.count, 45)
        XCTAssertEqual(service.bookPairings.count, 17)
        XCTAssertEqual(service.calendarPairings.count, 172)
        XCTAssertTrue(service.barDrinks.contains { $0.name.localizedCaseInsensitiveContains("Rémy") && $0.category == "Cognac" })
        XCTAssertTrue(service.bookPairings.contains { $0.cigar.localizedCaseInsensitiveContains("Opus") && $0.drink.localizedCaseInsensitiveContains("Remy") })
    }

    func testRemyMartinSuggestsOpusOrPadron() {
        let matches = CigarPairingService.shared.cigars(forDrink: "Rémy Martin XO", limit: 8)
        XCTAssertFalse(matches.isEmpty)
        XCTAssertTrue(
            matches.contains { $0.cigar.localizedCaseInsensitiveContains("Opus") || $0.cigar.localizedCaseInsensitiveContains("Padron") || $0.cigar.localizedCaseInsensitiveContains("Padrón") },
            "Got: \(matches.map(\.cigar).joined(separator: ", "))"
        )
    }

    func testCHCCigarNamesResolveInLocalCatalog() {
        let names = Self.chcCigarNames()
        XCTAssertEqual(names.count, 223, "Expected every cigar named on the CHC pairing site")

        let catalog = CatalogService.shared
        XCTAssertGreaterThan(catalog.all.count, 158, "CHC cigars should extend the local catalog")

        var misses: [String] = []
        for name in names {
            let ocr = catalog.resolveOCRTexts([name])
            let search = catalog.search(name, limit: 8)
            let hits = ocr.isEmpty ? search : ocr
            if hits.isEmpty || !hits.contains(where: { Self.hit($0.cigar, matches: name) }) {
                misses.append("\(name) -> \(hits.prefix(3).map { "\($0.cigar.brand) \($0.cigar.line) \($0.cigar.vitola)" }.joined(separator: ", "))")
            }
        }
        XCTAssertTrue(misses.isEmpty, "CHC names the local model missed:\n\(misses.joined(separator: "\n"))")
    }

    func testAccentedCHCNameFindsPadron() {
        let hits = CatalogService.shared.resolveOCRTexts(["Padrón 1964"])
        XCTAssertTrue(
            hits.contains { $0.cigar.brand == "Padron" && $0.cigar.line.localizedCaseInsensitiveContains("1964") },
            "Got: \(hits.map { "\($0.cigar.brand) \($0.cigar.line)" }.joined(separator: ", "))"
        )
    }

    func testUnknownCigarStillGetsFallbackPairings() {
        let pairings = CigarPairingService.shared.pairings(
            brand: "House",
            line: "Blend",
            vitola: "Robusto",
            wrapper: "Connecticut",
            country: nil,
            strength: "Mild"
        )
        XCTAssertGreaterThanOrEqual(pairings.count, 3)
        XCTAssertTrue(
            pairings.contains { $0.category == "Cognac" || $0.drink.localizedCaseInsensitiveContains("Rémy") || $0.drink.localizedCaseInsensitiveContains("Remy") },
            "Got: \(pairings.map { "\($0.drink) [\($0.category)]" }.joined(separator: ", "))"
        )
    }

    private static func chcCigarNames() -> [String] {
        let bundle = Bundle(for: HumidorCoreTests.self)
        let host = Bundle.main
        func load(_ name: String) -> Data? {
            let url = host.url(forResource: name, withExtension: "json")
                ?? bundle.url(forResource: name, withExtension: "json")
            guard let url else { return nil }
            return try? Data(contentsOf: url)
        }

        var names = Set<String>()
        if let data = load("chc_pairing_seeds"),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let cigars = json["cigars"] as? [[String: Any]] {
            for cigar in cigars {
                if let name = cigar["name"] as? String { names.insert(name) }
            }
        }
        if let data = load("chc_pairing_archive"),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let records = json["records"] as? [[String: Any]] {
            for record in records {
                if let name = record["cigar"] as? String { names.insert(name) }
            }
        }
        return names.sorted()
    }

    private static func hit(_ cigar: CatalogCigar, matches name: String) -> Bool {
        let query = Set(CatalogService.normalize(name).split(separator: " ").map(String.init).filter { $0.count > 1 })
        let hay = Set(
            CatalogService.normalize("\(cigar.brand) \(cigar.line) \(cigar.vitola)")
                .split(separator: " ")
                .map(String.init)
        )
        let distinctive = query.subtracting(["no", "de", "the", "y", "la", "el", "extra", "reference"])
        guard !distinctive.isEmpty else { return false }
        let overlap = distinctive.intersection(hay).count
        let leading = CatalogService.normalize(name).split(separator: " ").map(String.init).first { $0.count > 1 }
        // The CHC name "Cohiba no cubano" maps to the Non-Cuban catalog line.
        if name.localizedCaseInsensitiveContains("no cubano") {
            return hay.contains("cohiba") && hay.contains("cuban")
        }
        if let leading, hay.contains(leading) {
            return overlap >= 1
        }
        return overlap >= min(2, distinctive.count)
    }
}
