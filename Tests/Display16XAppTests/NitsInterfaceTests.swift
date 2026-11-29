import AppKit
import SwiftUI
import Testing
@testable import Display16XApp
@testable import DisplayCore

/// Brightness in nits on the cards and the display's page: from the makers' data sheets for
/// the test desk's models, asked for and entered for a model no sheet lists, and the bubble
/// above the bar: placed inside the bar, its room kept steady, and the track keeping its width
/// in every skin.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct NitsInterfaceTests {
    static func card(_ model: PanelModel, _ desk: SampleDesk, _ id: SystemDisplayID) -> PanelModel.Card? {
        model.cards.first { $0.tag == desk.tag(id) }
    }

    @Test("Both monitors of the test desk get an estimate from their makers' data sheets, and say so")
    func cards() async throws {
        let desk = await SurfaceCatalog.desk()
        let model = PanelModel(context: desk.context)
        defer { model.close() }
        let lenovo = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID))
        let lenovoScale = try #require(lenovo.nits, "the P32p-20 reports nothing, and its sheet says 350 nits")
        #expect(lenovoScale.source == .dataSheet)
        // The sample Lenovo is at 53%: 35 nits at the lowest step, a tenth of 350, and 53% of
        // the way from there to 350.
        #expect(lenovoScale.nits(at: lenovo.brightness.value).map(NitsScale.describe) == "≈ 200 nits")
        #expect(PanelText.nitsLowestSource(lenovoScale) == "Assumed")
        #expect(PanelText.nitsBasis(lenovo).hasSuffix("At the lowest step it is about 35 nits, assumed: a tenth of the maximum, typical of measured monitors. Enter the light at the lowest step for a closer estimate near the bottom."))
        #expect(PanelText.nitsSource(.dataSheet) == "Data sheet")
        #expect(PanelText.nitsTip(lenovo) == "Estimated from 350 nits at 100%, Lenovo's figure for the ThinkVision P32p-20. More on the display's page.")

        let lg = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lgID))
        let lgScale = try #require(lg.nits)
        #expect(lgScale.source == .dataSheet, "the sheet's SDR figure before the EDID's")
        // The sample LG is at 68%: 56 nits at the lowest step, as measured, and 68% of the way
        // from there to 300.
        #expect(lgScale.nits(at: lg.brightness.value).map(NitsScale.describe) == "≈ 220 nits")
        #expect(PanelText.nitsLowestSource(lgScale) == "Measured")
        #expect(PanelText.nitsBasis(lg) == "An estimate, not a measurement: a straight line from the lowest step to 100%, and software dimming below that. 300 nits at 100% is LG's figure for the DualUp 28MQ780. Enter your own figure to use it instead. At the lowest step it is 56 nits, as Tom's Hardware measured the DualUp 28MQ780.")
    }

    @Test("A model no sheet lists and that reports nothing: no estimate, and the card asks for the maximum")
    func unlisted() async throws {
        let desk = await SurfaceCatalog.desk(lenovoName: NitsInterfaceTests.unlistedName)
        let model = PanelModel(context: desk.context)
        defer { model.close() }
        let lenovo = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID))
        #expect(lenovo.nits == nil)
        #expect(lenovo.offersNits, "so the card shows Add nits")
        #expect(PanelText.nitsTip(lenovo) == "No estimate in nits: this monitor does not report its brightness, and its model is not in Display 16X's data sheets. Click Add nits to give its maximum.")
        #expect(PanelText.nitsBasis(lenovo).hasPrefix("This monitor does not report its brightness, and its model is not in Display 16X's data sheets."))
        #expect(PanelText.nitsAskLabel(lenovo) == "Add the brightness in nits for \(NitsInterfaceTests.unlistedName)")
        model.askNits(tag: lenovo.tag)
        #expect(model.nitsAsked == lenovo.tag, "the page that opens next goes to the field")
    }

    /// A Lenovo model name that no data sheet lists.
    static let unlistedName = "LEN N00-00"

    @Test("Leaving the field or closing the page saves what was typed, and only when it differs from what is shown")
    func fieldSaves() {
        #expect(!NumberField.changed("350", from: 350), "a sheet's figure clicked through is not stored as the user's")
        #expect(!NumberField.changed(" 350 ", from: 350))
        #expect(!NumberField.changed("", from: nil))
        #expect(NumberField.changed("320", from: 350))
        #expect(NumberField.changed("350", from: nil))
        #expect(NumberField.changed("", from: 350), "emptied: the user's value is taken away")
        #expect(NumberField.changed("40", from: 40.5))
    }

    @Test("A maximum entered on the page gives an unlisted monitor an estimate; clearing it takes the estimate away; a wrong value is refused")
    func enterOnThePage() async throws {
        let desk = await SurfaceCatalog.desk(lenovoName: NitsInterfaceTests.unlistedName)
        let model = PanelModel(context: desk.context)
        defer { model.close() }
        let tag = desk.tag(SampleDesk.lenovoID)

        model.setNits(.nitsMaximum, "350", tag: tag)
        await desk.until { NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID)?.nits != nil }
        var lenovo = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID))
        #expect(lenovo.nits?.maximum == 350)
        #expect(lenovo.nits?.source == .entered)
        #expect(PanelText.nitsSource(.entered) == "Entered")
        #expect(model.message == nil)

        model.setNits(.nitsMinimum, "500", tag: tag)
        await desk.until { model.message != nil }
        #expect(model.message == "\(NitsInterfaceTests.unlistedName): the lowest step has to be below the maximum, 350 nits.")

        model.setNits(.nitsMaximum, "", tag: tag)
        await desk.until { NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID)?.nits == nil }
        lenovo = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID))
        #expect(lenovo.nits == nil, "cleared: the percentage alone again")
    }

    @Test("The bubble is centered on the fill's end and never goes past the bar's ends")
    func bubblePlace() {
        #expect(BarBubble.leading(bubble: 80, width: 316, filled: 150) == 110)
        #expect(BarBubble.leading(bubble: 80, width: 316, filled: 30) == 0, "near 0%: held at the leading end")
        #expect(BarBubble.leading(bubble: 80, width: 316, filled: 316) == 236, "at 100%: held at the trailing end")
        #expect(BarBubble.leading(bubble: 400, width: 316, filled: 150) == 0, "wider than the bar: from its leading end")
    }

    @Test("The room above the bar stays where the estimate drops out, so the card keeps its height while dragged to 0%")
    func roomKept() {
        let width: CGFloat = Skin.size.panelWidth - Skin.space.xl * 2
        // No lowest step entered: no estimate at the hardware's 0.
        let estimate: (Double) -> String? = { $0 == 0 ? nil : "≈ 295 nits" }
        let atZero = ValueBarWidth.measure(ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 0, secondary: estimate) { _, _ in }, width: width)
        let atFull = ValueBarWidth.measure(ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 1, secondary: estimate) { _, _ in }, width: width)
        let without = ValueBarWidth.measure(ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 0) { _, _ in }, width: width)
        let asking = ValueBarWidth.measure(ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 0.5, prompt: BarPrompt(label: "Add nits", help: "", accessibilityLabel: "Add nits", action: {})) { _, _ in }, width: width)
        #expect(atZero.places == atFull.places, "at 0% \(atZero.places), at 100% \(atFull.places)")
        #expect(atZero.places.map(\.height) == without.places.map { $0.height + BarBubble.room }, "nothing to show or ask: no room; with an estimate: the bubble's room")
        #expect(asking.places == atFull.places, "asking takes the same room, so the card keeps its height once a maximum is given")
    }

    @Test("With the longest estimate, the track keeps its place across and its width in every skin; the bar grows by the bubble's room alone")
    func widthInEverySkin() async throws {
        let width: CGFloat = Skin.size.panelWidth - Skin.space.xl * 2
        let plain = ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 1) { _, _ in }
        let reference = ValueBarWidth.measure(plain, width: width)
        let long = ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 1, secondary: { _ in "≈ 1,000 nits" }) { _, _ in }
        let dragged = ValueBar(title: "Bar", symbol: Skin.symbol.brightness, value: 1, secondary: { _ in "≈ 1,000 nits" }, showing: .drag(1)) { _, _ in }
        let saved: Theme = SkinStore.shared.theme
        let themes: [Theme] = Theme.skins.map { $0.theme(macAccent: SampleDesk.macAccent) }
            + [Theme.resolve(InterfaceSettings(skin: Theme.customID), macAccent: SampleDesk.macAccent)]
        for theme in themes {
            // The skin is changed and put back between two yields, so no other test sees it.
            await Task.yield()
            SkinStore.shared.theme = theme
            let measured = [ValueBarWidth.measure(long, width: width), ValueBarWidth.measure(dragged, width: width)]
            let room: CGFloat = BarBubble.room
            SkinStore.shared.theme = saved
            for (index, result) in measured.enumerated() {
                let label = "\(theme.name), \(index == 0 ? "resting" : "dragged")"
                #expect(result.places.map(\.minX) == reference.places.map(\.minX) && result.places.map(\.width) == reference.places.map(\.width), "\(label): placed at \(result.places)")
                #expect(result.places.map(\.height) == reference.places.map { $0.height + room }, "\(label): \(result.places)")
                #expect(result.sliders.map(\.width) == reference.sliders.map(\.width) && result.sliders.map(\.minX) == reference.sliders.map(\.minX), "\(label): \(result.sliders)")
            }
        }
    }
}
