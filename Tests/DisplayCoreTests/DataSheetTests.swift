import Foundation
import Testing
@testable import DisplayCore

/// The makers' figures: found by the EDID's maker code and model name, and the list itself
/// kept sound.
@Suite("Data sheets")
struct DataSheetTests {
    @Test("The EDID's maker number becomes its three letters")
    func makerCodes() {
        #expect(DataSheets.makerCode(0x30AE) == "LEN")
        #expect(DataSheets.makerCode(0x1E6D) == "GSM")
        #expect(DataSheets.makerCode(0x10AC) == "DEL")
        #expect(DataSheets.makerCode(0x09D1) == "BNQ")
        #expect(DataSheets.makerCode(0x06B3) == "AUS")
        #expect(DataSheets.makerCode(0) == nil, "no letters in it")
        #expect(DataSheets.makerCode(0x1_0000) == nil, "more than two bytes")
    }

    @Test("A model is found by the name in its EDID, with or without the maker's word, in any case and spacing")
    func lookup() throws {
        let lenovo = try #require(DataSheets.entry(vendor: 0x30AE, productName: "LEN P32p-20"))
        #expect(lenovo.nits == 350)
        #expect(lenovo.maker == "Lenovo" && lenovo.model == "ThinkVision P32p-20")
        #expect(DataSheets.entry(vendor: 0x30AE, productName: "P32P-20 ")?.nits == 350)
        #expect(DataSheets.entry(vendor: 0x10AC, productName: "DELL U2723QE")?.nits == 400)
        #expect(DataSheets.entry(vendor: 0x09D1, productName: "BenQ PD2725U")?.nits == 250)
        #expect(DataSheets.entry(vendor: 0x06B3, productName: "PA278QV")?.nits == 350)
        #expect(DataSheets.entry(vendor: 0x06B3, productName: "ASUS PA278QV")?.nits == 350)
        #expect(DataSheets.entry(vendor: 0x1E6D, productName: "LG SDQHD")?.model == "DualUp 28MQ780")
    }

    @Test("Nothing is found for a name LG gives several models, another maker's code, a near name or no name")
    func notFound() {
        #expect(DataSheets.entry(vendor: 0x1E6D, productName: "LG HDR 4K") == nil)
        #expect(DataSheets.entry(vendor: 0x10AC, productName: "LEN P32p-20") == nil, "the model under another maker's code")
        #expect(DataSheets.entry(vendor: 0x10AC, productName: "DELL U2723Q") == nil, "a near name is another model")
        #expect(DataSheets.entry(vendor: 0x10AC, productName: "DELL U2722DE")?.model == "UltraSharp U2722DE")
        #expect(DataSheets.entry(vendor: 0x30AE, productName: nil) == nil)
        #expect(DataSheets.entry(vendor: nil, productName: "LEN P32p-20") == nil)
    }

    @Test("Every row is sound: a desktop monitor's brightness, a maker code, a name to match, and no model twice")
    func listIsSound() {
        var seen: Set<String> = []
        for entry in DataSheets.entries {
            #expect((150...2_000).contains(entry.nits), "\(entry.model): \(entry.nits) nits")
            #expect(!entry.vendors.isEmpty && entry.vendors.allSatisfy { $0.count == 3 && $0.allSatisfy(\.isUppercase) }, "\(entry.model): \(entry.vendors)")
            let key = DataSheets.key(entry.edidName)
            #expect(!key.isEmpty, "\(entry.model) has no name to match")
            #expect(key.count <= 13, "\(entry.model): an EDID name has 13 characters at most")
            for vendor in entry.vendors {
                #expect(seen.insert("\(vendor) \(key)").inserted, "\(entry.model) is listed twice")
            }
            #expect(DataSheets.entry(vendor: DataSheetTests.number(entry.vendors[0]), productName: entry.edidName) == entry, "\(entry.model) is not found by its own name")
        }
    }

    /// The number macOS reports for a three-letter maker code.
    static func number(_ code: String) -> UInt32 {
        code.unicodeScalars.reduce(0) { ($0 << 5) | (UInt32($1.value) - 64) }
    }
}
