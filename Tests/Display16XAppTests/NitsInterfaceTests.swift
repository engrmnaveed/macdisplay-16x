import AppKit
import SwiftUI
import Testing
@testable import Display16XApp
@testable import DisplayCore

/// Brightness in nits on the cards and the display's page: from the LG's EDID, entered for
/// the Lenovo, and the bubble above the bar: placed inside the bar, its room kept steady, and
/// the track keeping its width in every skin.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct NitsInterfaceTests {
    static func card(_ model: PanelModel, _ desk: SampleDesk, _ id: SystemDisplayID) -> PanelModel.Card? {
        model.cards.first { $0.tag == desk.tag(id) }
    }

    @Test("The LG's card gives an estimate from its EDID; the Lenovo's shows the percentage alone and says where to give a maximum")
    func cards() async throws {
        let desk = await SurfaceCatalog.desk()
        let model = PanelModel(context: desk.context)
        defer { model.close() }
        let lg = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lgID))
        let scale = try #require(lg.nits)
        #expect(scale.source == .monitor)
        // The sample LG is at 68%: 0.68 × 295.37 nits.
        #expect(scale.nits(at: lg.brightness.value).map(NitsScale.describe) == "≈ 200 nits")
        #expect(PanelText.nitsTip(lg) == "Estimated from 295 nits at 100%, from the monitor's EDID. More on the display's page.")
        #expect(PanelText.nitsBasis(lg).hasPrefix("An estimate, not a measurement: a straight line from the lowest step to 100%, and software dimming below that. 295 nits at 100% is what the monitor reports in its EDID. Without the light at the lowest step"))

        let lenovo = try #require(NitsInterfaceTests.card(model, desk, SampleDesk.lenovoID))
        #expect(lenovo.nits == nil)
        #expect(lenovo.offersNits)
        #expect(PanelText.nitsTip(lenovo) == "No estimate in nits: this monitor does not report its brightness. Give its maximum on its page.")
        #expect(PanelText.nitsBasis(lenovo).hasPrefix("This monitor does not report its brightness."))
    }

    @Test("A maximum entered on the page gives the Lenovo an estimate; clearing it takes the estimate away; a wrong value is refused")
    func enterOnThePage() async throws {
        let desk = await SurfaceCatalog.desk()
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
        #expect(model.message == "LEN P32p-20: the lowest step has to be below the maximum, 350 nits.")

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
        #expect(atZero.places == atFull.places, "at 0% \(atZero.places), at 100% \(atFull.places)")
        #expect(atZero.places.map(\.height) == without.places.map { $0.height + BarBubble.room }, "no maximum: no room; with one: the bubble's room")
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
