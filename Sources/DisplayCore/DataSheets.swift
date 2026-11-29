import Foundation

/// Brightness at 100% as monitor makers publish it, for the estimate in nits. Most SDR monitors
/// do not say their brightness in their EDID, and an HDR monitor's EDID gives its peak for HDR
/// content, not its SDR brightness. The figure here is the maker's typical brightness, the SDR
/// one where a sheet gives both. Matched by the EDID's maker code and the model in its name;
/// nothing is looked up over the network.
///
/// Each figure was read from the maker's own spec page, data sheet or manual in November 2026,
/// unless its line says otherwise. A model is in the list only when its figure was found; a
/// guess never is. Add a model by its EDID name, as `display16x displays` shows it.
public struct DataSheetEntry: Sendable, Equatable {
    /// The maker as people know it: "Lenovo".
    public let maker: String
    /// The model as the maker sells it: "ThinkVision P32p-20".
    public let model: String
    /// The EDID maker codes it may carry: "LEN".
    public let vendors: [String]
    /// The model as the monitor names itself in its EDID, without the maker's word:
    /// "P32p-20" for "LEN P32p-20". Compared without case, spaces or punctuation.
    public let edidName: String
    /// Typical brightness at 100%, in nits.
    public let nits: Double
    /// The light of white at the lowest brightness step, in nits, where a review measured it.
    public let lowest: Double?
    /// Who measured it: "RTINGS".
    public let lowestMeasuredBy: String?

    init(_ maker: String, _ model: String, vendors: [String], edid edidName: String, nits: Double, lowest: (nits: Double, by: String)? = nil) {
        self.maker = maker
        self.model = model
        self.vendors = vendors
        self.edidName = edidName
        self.nits = nits
        self.lowest = lowest?.nits
        self.lowestMeasuredBy = lowest?.by
    }
}

public enum DataSheets {
    public static let entries: [DataSheetEntry] = lenovo + dell + benq + asus + hp + lg

    // Lenovo PSREF, one page per model.
    static let lenovo: [DataSheetEntry] = sheet("Lenovo", vendors: ["LEN"], [
        ("ThinkVision E24-28", "E24-28", 250),
        ("ThinkVision E27q-20", "E27q-20", 350),
        ("ThinkVision P24h-30", "P24h-30", 300),
        ("ThinkVision P24q-20", "P24q-20", 300),
        ("ThinkVision P27h-20", "P27h-20", 350),
        ("ThinkVision P27h-30", "P27h-30", 350),
        ("ThinkVision P27q-20", "P27q-20", 350),
        ("ThinkVision P27q-30", "P27q-30", 350),
        ("ThinkVision P27u-20", "P27u-20", 400), // typical; 450 is its peak
        ("ThinkVision P32p-20", "P32p-20", 350),
        ("ThinkVision P32p-30", "P32p-30", 350),
        ("ThinkVision P34w-20", "P34w-20", 300),
        ("ThinkVision P40w-20", "P40w-20", 300),
        ("ThinkVision T24i-20", "T24i-20", 250),
        ("ThinkVision T24i-30", "T24i-30", 250),
        ("ThinkVision T27h-20", "T27h-20", 350),
        ("ThinkVision T27h-30", "T27h-30", 350),
        ("ThinkVision T27i-10", "T27i-10", 250),
        ("ThinkVision T27i-30", "T27i-30", 300),
        ("ThinkVision T27p-30", "T27p-30", 350),
        ("ThinkVision T27q-20", "T27q-20", 350),
        ("ThinkVision T32p-20", "T32p-20", 350),
    ])

    // Dell data sheets and user's guides. U2424H from a reseller's listing of Dell's figure.
    static let dell: [DataSheetEntry] = sheet("Dell", vendors: ["DEL"], [
        ("UltraSharp U2419H", "U2419H", 250),
        ("UltraSharp U2421E", "U2421E", 350),
        ("UltraSharp U2422H", "U2422H", 250),
        ("UltraSharp U2424H", "U2424H", 250),
        ("UltraSharp U2720Q", "U2720Q", 350),
        ("UltraSharp U2722D", "U2722D", 350),
        ("UltraSharp U2722DE", "U2722DE", 350),
        ("UltraSharp U2723QE", "U2723QE", 400),
        ("UltraSharp U3223QE", "U3223QE", 400),
        ("UltraSharp U3421WE", "U3421WE", 300),
        ("UltraSharp U3423WE", "U3423WE", 300),
        ("P2419H", "P2419H", 250),
        ("P2422H", "P2422H", 250),
        ("P2423D", "P2423D", 300),
        ("P2723D", "P2723D", 350),
        ("P2723QE", "P2723QE", 350),
    ])

    // BenQ spec pages. PD2700U from BenQ's figure as quoted in a review.
    static let benq: [DataSheetEntry] = sheet("BenQ", vendors: ["BNQ"], [
        ("PD2700U", "PD2700U", 350),
        ("PD2705U", "PD2705U", 250), // typical; 350 is its HDR peak
        ("PD2725U", "PD2725U", 250), // typical; 400 is its HDR peak
        ("PD3220U", "PD3220U", 250), // typical; 300 is its HDR peak
        ("SW271C", "SW271C", 300),
    ])

    // ASUS tech specs. PA278CV from a reseller's listing of ASUS's figure.
    static let asus: [DataSheetEntry] = sheet("ASUS", vendors: ["AUS"], [
        ("ProArt PA278CV", "PA278CV", 350),
        ("ProArt PA278QV", "PA278QV", 350),
        ("ProArt PA279CV", "PA279CV", 350),
        ("ProArt PA329CV", "PA329CV", 350), // typical; 400 is its HDR peak
    ])

    // HP product specifications.
    static let hp: [DataSheetEntry] = sheet("HP", vendors: ["HWP", "HPN"], [
        ("E27q G4", "E27q G4", 250),
        ("Z27k G3", "Z27k G3", 350),
    ])

    // LG spec pages. LG names most models alike in the EDID ("LG HDR 4K" covers several), so
    // only names that belong to one model are here. "Brightness (Min.)" on LG's pages is the
    // least a unit's maximum may be, not the light at the lowest step.
    static let lg: [DataSheetEntry] = sheet("LG", vendors: ["GSM"], [
        ("DualUp 28MQ780", "SDQHD", 300),
    ])

    /// One maker's rows: the model as sold, its EDID name, and its typical nits.
    private static func sheet(_ maker: String, vendors: [String], _ rows: [(model: String, edid: String, nits: Double)]) -> [DataSheetEntry] {
        rows.map { DataSheetEntry(maker, $0.model, vendors: vendors, edid: $0.edid, nits: $0.nits, lowest: measuredLowest["\(maker) \($0.model)"]) }
    }

    /// The light at the lowest brightness step, as reviews measured it, in November 2026. No
    /// maker publishes it. The share of the maximum runs from 8% to 19% here, a tenth in the
    /// middle: `NitsScale.typicalLowestShare`.
    static let measuredLowest: [String: (nits: Double, by: String)] = [
        "Dell UltraSharp U2720Q": (29, "RTINGS"),
        "Dell UltraSharp U2723QE": (33, "RTINGS"),
        "Dell UltraSharp U3223QE": (36, "RTINGS"),
        "ASUS ProArt PA278CV": (38, "RTINGS"),
        "ASUS ProArt PA278QV": (55, "RTINGS"),
        "LG DualUp 28MQ780": (56, "Tom's Hardware"),
    ]

    /// Words a maker puts before the model in an EDID name, as `key` writes them.
    static let makerWords: [String] = ["LENOVO", "THINKVISION", "LEN", "DELL", "BENQ", "ASUS", "HP", "LG"]

    /// The three letters of an EDID maker code, from the number macOS reports: "LEN" for 0x30AE.
    public static func makerCode(_ vendor: UInt32) -> String? {
        let letters: [UInt32] = [(vendor >> 10) & 0x1F, (vendor >> 5) & 0x1F, vendor & 0x1F]
        guard vendor <= 0x7FFF, letters.allSatisfy({ (1...26).contains($0) }) else { return nil }
        return String(letters.map { Character(UnicodeScalar(UInt8($0 + 64))) })
    }

    /// A name without case, spaces or punctuation: "P32P20" for "P32p-20".
    static func key(_ name: String) -> String {
        String(name.uppercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }.map(Character.init))
    }

    private static let index: [String: [String: DataSheetEntry]] = {
        var index: [String: [String: DataSheetEntry]] = [:]
        for entry in entries {
            for vendor in entry.vendors { index[vendor, default: [:]][key(entry.edidName)] = entry }
        }
        return index
    }()

    /// The maker's figure for a monitor, by the maker code and the name in its EDID. Nil for a
    /// monitor that is not in the list.
    public static func entry(vendor: UInt32?, productName: String?) -> DataSheetEntry? {
        guard let vendor, let code = makerCode(vendor), let models = index[code], let productName else { return nil }
        let name = key(productName)
        if let found = models[name] { return found }
        for word in makerWords where name.hasPrefix(word) && name.count > word.count {
            if let found = models[String(name.dropFirst(word.count))] { return found }
        }
        return nil
    }
}
