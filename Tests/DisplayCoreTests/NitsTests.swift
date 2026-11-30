import Foundation
import Testing
@testable import DisplayCore

/// Brightness in nits: what the EDID gives, the mapping from the scale, which value wins
/// (entered, the maker's data sheet, the EDID), and the two values through the engine.
@Suite("Brightness in nits")
@MainActor
struct NitsTests {
    /// An EDID whose CTA extension carries HDR static metadata with these luminance code values.
    static func edid(maxCode: UInt8?, frameAverageCode: UInt8 = 82, minCode: UInt8 = 81) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 256)
        bytes[0..<8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        bytes[8] = 0x1E
        bytes[9] = 0x6D
        bytes[128] = 0x02
        bytes[129] = 0x03
        var block: [UInt8] = []
        if let maxCode {
            // Tag 7 (extended), length 6: extended tag 6, EOTFs (SDR and PQ), metadata type 1, then the three code values.
            block = [0xE6, 0x06, 0x05, 0x01, maxCode, frameAverageCode, minCode]
        }
        bytes[130] = UInt8(4 + block.count)
        for (index, byte) in block.enumerated() { bytes[132 + index] = byte }
        return bytes
    }

    @Test("The LG's EDID, as captured: 295 nits at most and a black level of 0.3")
    func edidLuminance() throws {
        let luminance = try #require(EDIDLuminance(edid: NitsTests.edid(maxCode: 82)))
        #expect(abs(luminance.maximum - 295.37) < 0.01)
        #expect(abs((luminance.minimum ?? 0) - 0.298) < 0.001)
        #expect(EDIDInfo(bytes: NitsTests.edid(maxCode: 82))?.luminance == luminance)
        #expect(EDIDLuminance(edid: NitsTests.edid(maxCode: nil)) == nil, "no HDR block, no luminance")
        #expect(EDIDLuminance(edid: Array(NitsTests.edid(maxCode: 82).prefix(128))) == nil, "no extension, no luminance")
    }

    @Test("A luminance code of 0 is \"not indicated\": no maximum, no minimum, and a monitor outside the list asks for its nits")
    func zeroCodesAreNotIndicated() async throws {
        let zeros = NitsTests.edid(maxCode: 0, frameAverageCode: 0, minCode: 0)
        #expect(EDIDLuminance(edid: zeros) == nil, "not 50 × 2^0 = 50 nits")
        #expect(EDIDInfo(bytes: zeros)?.luminance == nil)
        let noMinimum = try #require(EDIDLuminance(edid: NitsTests.edid(maxCode: 82, minCode: 0)))
        #expect(abs(noMinimum.maximum - 295.37) < 0.01)
        #expect(noMinimum.minimum == nil, "not a black level of 0")

        // The same block on a monitor the data sheets do not list: no estimate, and the card
        // offers Add nits (it shows the prompt when nits are offered but not known).
        let rig = Rig(features: .withNits)
        var monitor = NitsTests.unlisted(Fixture.lg(), as: "LG HDR 4K")
        monitor.reportedLuminance = EDIDInfo(bytes: zeros)?.luminance
        rig.plug(monitor)
        await rig.start()
        let tag = try #require(rig.registry.liveDisplay(for: Fixture.lgID)?.tag)
        #expect(rig.controls.nitsScale(for: tag) == nil)
        #expect(rig.controls.offersNits(for: tag))
    }

    static let hardwareOnly = BrightnessComposition(switchover: 0.2, hardwareFloor: 0, hasHardware: true, hasSoftware: false)
    static let withDimming = BrightnessComposition(switchover: 0.2, hardwareFloor: 0, hasHardware: true, hasSoftware: true)

    @Test("Across the hardware range: a straight line from the lowest step to the maximum")
    func hardwareRange() {
        let scale = NitsScale(maximum: 300, source: .monitor, composition: NitsTests.hardwareOnly, softwareZero: 0.2)
        #expect(scale.nits(at: 1) == 300)
        #expect(scale.nits(at: 0.5) == 150)
        #expect(scale.nits(at: 0) == nil, "nothing honest to say at the lowest step without its light")
        let measured = NitsScale(maximum: 300, minimum: 40, source: .entered, composition: NitsTests.hardwareOnly, softwareZero: 0.2)
        #expect(measured.nits(at: 0) == 40)
        #expect(measured.nits(at: 0.5) == 170)
        #expect(measured.nits(at: 1) == 300)
    }

    @Test("Below the switchover, software dimming scales what is left by its gain to the power of the gamma")
    func softwareDimming() throws {
        let scale = NitsScale(maximum: 300, minimum: 40, source: .entered, composition: NitsTests.withDimming, softwareZero: 0.2)
        #expect(scale.nits(at: 0.2) == 40, "at the switchover the hardware is at its lowest step and the picture undimmed")
        // Halfway down the software range: gain 0.2 + 0.5 × 0.8 = 0.6.
        let halfway = try #require(scale.nits(at: 0.1))
        #expect(abs(halfway - 40 * pow(0.6, 2.2)) < 0.000_1)
        let bottom = try #require(scale.nits(at: 0))
        #expect(abs(bottom - 40 * pow(0.2, 2.2)) < 0.000_1)
        #expect(abs((scale.nits(at: 0.6) ?? 0) - 170) < 0.000_1, "the hardware range starts at the switchover")
        let unknownLow = NitsScale(maximum: 300, source: .monitor, composition: NitsTests.withDimming, softwareZero: 0.2)
        #expect(unknownLow.nits(at: 0.1) == nil, "dimmed below a lowest step whose light is not known")
    }

    @Test("The readout: five-nit steps from 100, whole nits from 10, tenths below")
    func readout() {
        #expect(NitsScale.describe(155) == "≈ 155 nits")
        #expect(NitsScale.describe(157.4) == "≈ 155 nits")
        #expect(NitsScale.describe(1_000) == "≈ 1,000 nits")
        #expect(NitsScale.describe(1_234) == "≈ 1,235 nits")
        #expect(NitsScale.describe(12.4) == "≈ 12 nits")
        #expect(NitsScale.describe(3.21) == "≈ 3.2 nits")
        #expect(NitsScale.describe(0.4) == "< 1 nit")
    }

    /// A monitor under a model name the data sheets do not list.
    static func unlisted(_ snapshot: DisplaySnapshot, as name: String) -> DisplaySnapshot {
        var renamed = snapshot
        renamed.identifiers.productName = name
        renamed.name = name
        return renamed
    }

    /// The LG with its EDID's luminance, and the Lenovo without. Listed, they are the models
    /// of the test desk, both in the data sheets; unlisted, the LG goes by a name LG gives
    /// several models and the Lenovo by one no sheet has.
    private func makeRig(listed: Bool = false) async -> Rig {
        let rig = Rig(features: .withNits)
        rig.engine.extensions = [NitsCommands(registry: rig.registry, settings: rig.settings, controls: rig.controls)]
        var lg = listed ? Fixture.lg() : NitsTests.unlisted(Fixture.lg(), as: "LG HDR 4K")
        lg.reportedLuminance = EDIDLuminance(maximum: 295.37, minimum: 0.298)
        rig.plug(listed ? Fixture.lenovo() : NitsTests.unlisted(Fixture.lenovo(), as: "LEN N00-00"))
        rig.plug(lg)
        await rig.start()
        return rig
    }

    private func tag(_ rig: Rig, _ id: SystemDisplayID) -> DisplayTag {
        rig.registry.liveDisplay(for: id)!.tag
    }

    @Test("The maker's data sheet gives the maximum for a listed model, before the EDID; a value entered still wins, and clearing it brings the sheet back")
    func dataSheet() async throws {
        let rig = await makeRig(listed: true)
        let lg = tag(rig, Fixture.lgID)
        let lenovo = tag(rig, Fixture.lenovoID)
        let lenovoScale = try #require(rig.controls.nitsScale(for: lenovo))
        #expect(lenovoScale.source == .dataSheet)
        #expect(lenovoScale.maximum == 350)
        #expect(lenovoScale.sheet?.model == "ThinkVision P32p-20")
        let lgScale = try #require(rig.controls.nitsScale(for: lg))
        #expect(lgScale.source == .dataSheet, "the sheet's SDR figure wins over the EDID's HDR one")
        #expect(lgScale.maximum == 300)

        let got = try #require(await rig.run(.get, .nitsMaximum, on: .tag(lenovo.rawValue)).entries.first)
        #expect(got.actual == .number(350))
        #expect(got.detail == "from Lenovo's data sheet for the ThinkVision P32p-20")

        // The light at the lowest step: measured by a review for the LG, a tenth of the
        // maximum for the Lenovo, which nobody measured.
        #expect(lgScale.minimum == 56 && lgScale.minimumSource == .measured)
        #expect(lenovoScale.minimum == 35 && lenovoScale.minimumSource == .assumed)
        let lgLow = try #require(await rig.run(.get, .nitsMinimum, on: .tag(lg.rawValue)).entries.first)
        #expect(lgLow.actual == .number(56))
        #expect(lgLow.detail == "measured by Tom's Hardware for the DualUp 28MQ780")
        #expect(await rig.run(.get, .nitsMinimum, on: .tag(lenovo.rawValue)).entries.first?.detail == "assumed: a tenth of the maximum, typical of measured monitors")

        // The lowest step is measured against the sheet's maximum: no need to enter one first.
        let low = await rig.run(.set, .nitsMinimum, on: .tag(lenovo.rawValue), value: .choice("40"))
        #expect(low.error == nil && low.entries.first?.outcome == .confirmed)
        #expect(rig.controls.nitsScale(for: lenovo)?.minimum == 40)
        #expect(rig.controls.nitsScale(for: lenovo)?.minimumSource == .entered)
        _ = await rig.run(.set, .nitsMinimum, on: .tag(lenovo.rawValue), value: .choice("none"))
        #expect(rig.controls.nitsScale(for: lenovo)?.minimumSource == .assumed, "cleared: a tenth of the maximum again")

        _ = await rig.run(.set, .nitsMaximum, on: .tag(lenovo.rawValue), value: .choice("320"))
        #expect(rig.controls.nitsScale(for: lenovo)?.source == .entered)
        #expect(rig.controls.nitsScale(for: lenovo)?.maximum == 320)
        _ = await rig.run(.set, .nitsMaximum, on: .tag(lenovo.rawValue), value: .choice("none"))
        #expect(rig.controls.nitsScale(for: lenovo)?.source == .dataSheet, "clearing it goes back to the sheet")
        #expect(rig.settings.recordSettings(lenovo).display.nitsMaximum == nil, "the sheet's figure is never stored as the user's")
    }

    @Test("A monitor's 0% is its dimmest backlight, not darkness: the LG at 1% without dimming is about 58 nits, not 3")
    func lowestStepIsLit() async throws {
        // Seen by the owner on test build 244: the LG at 1%, software dimming off, read
        // "≈ 3.4 nits" while the screen was plainly lit.
        let rig = await makeRig(listed: true)
        let lg = tag(rig, Fixture.lgID)
        let scale = try #require(rig.controls.nitsScale(for: lg))
        let atOne = try #require(scale.nits(at: 0.01))
        #expect(abs(atOne - (56 + 244 * 0.01)) < 0.000_1)
        #expect(NitsScale.describe(atOne) == "≈ 58 nits")
        #expect(scale.nits(at: 0) == 56, "said at the lowest step too")

        // Unlisted, with no measurement: a tenth of the maximum, never 0.
        let unlisted = await makeRig()
        let edidOnly = try #require(unlisted.controls.nitsScale(for: tag(unlisted, Fixture.lgID)))
        #expect(edidOnly.minimumSource == .assumed)
        #expect(abs((edidOnly.minimum ?? 0) - 29.537) < 0.001)
        #expect(abs((edidOnly.nits(at: 0) ?? 0) - 29.537) < 0.001)
    }

    @Test("Unlisted, the maximum comes from the value entered, else the monitor's EDID, else nowhere: then no nits")
    func sources() async throws {
        let rig = await makeRig()
        let lg = tag(rig, Fixture.lgID)
        let lenovo = tag(rig, Fixture.lenovoID)
        #expect(rig.controls.nitsScale(for: lg)?.source == .monitor)
        #expect(abs((rig.controls.nitsScale(for: lg)?.maximum ?? 0) - 295.37) < 0.01)
        #expect(rig.controls.nitsScale(for: lenovo) == nil)
        #expect(rig.controls.offersNits(for: lenovo), "the page offers a field for it")

        _ = await rig.run(.set, .nitsMaximum, on: .tag(lg.rawValue), value: .choice("350"))
        #expect(rig.controls.nitsScale(for: lg)?.source == .entered)
        #expect(rig.controls.nitsScale(for: lg)?.maximum == 350, "the value entered wins over the monitor's")
        _ = await rig.run(.set, .nitsMaximum, on: .tag(lg.rawValue), value: .choice("none"))
        #expect(rig.controls.nitsScale(for: lg)?.source == .monitor, "clearing it goes back to the monitor's")

        _ = await rig.run(.set, .nitsMaximum, on: .tag(lenovo.rawValue), value: .choice("350 nits"))
        #expect(rig.controls.nitsScale(for: lenovo)?.maximum == 350)
        #expect(rig.settings.recordSettings(lenovo).display.nitsMaximum == 350, "kept with the display's record")
    }

    @Test("The values are checked: a number of nits, and a lowest step below the maximum")
    func checks() async throws {
        let rig = await makeRig()
        let lenovo = tag(rig, Fixture.lenovoID)
        func detail(_ feature: FeatureID, _ text: String) async -> String? {
            let result = await rig.run(.set, feature, on: .tag(lenovo.rawValue), value: .choice(text))
            return result.error ?? result.entries.first?.detail
        }
        #expect(await detail(.nitsMinimum, "40") == "enter the maximum first: the lowest step is measured against it")
        #expect(await detail(.nitsMaximum, "bright") == "\"bright\" is not a number of nits")
        #expect(await detail(.nitsMaximum, "0") == "a number of nits from 1 to 10000")
        _ = await rig.run(.set, .nitsMaximum, on: .tag(lenovo.rawValue), value: .choice("350"))
        #expect(await detail(.nitsMinimum, "400") == "the lowest step has to be below the maximum, 350 nits")
        _ = await rig.run(.set, .nitsMinimum, on: .tag(lenovo.rawValue), value: .choice("40"))
        #expect(rig.controls.nitsScale(for: lenovo)?.minimum == 40)
        let got = try #require(await rig.run(.get, .nitsMaximum, on: .tag(lenovo.rawValue)).entries.first)
        #expect(got.actual == .number(350))
        #expect(got.detail == "entered")
    }

    @Test("Reading brightness says the estimate too")
    func getSaysTheEstimate() async throws {
        let rig = await makeRig()
        let lg = tag(rig, Fixture.lgID)
        _ = await rig.run(.set, .brightness, on: .tag(lg.rawValue), value: .absolute(0.5))
        let entry = try #require(await rig.run(.get, .brightness, on: .tag(lg.rawValue), options: CommandOptions(refresh: true)).entries.first)
        #expect(entry.outcome == .confirmed)
        // 29.5 nits at the lowest step, a tenth of 295.37, and halfway up from there.
        #expect(entry.detail == "≈ 160 nits")
        let lenovo = tag(rig, Fixture.lenovoID)
        #expect(await rig.run(.get, .brightness, on: .tag(lenovo.rawValue), options: CommandOptions(refresh: true)).entries.first?.detail == nil)
    }
}
