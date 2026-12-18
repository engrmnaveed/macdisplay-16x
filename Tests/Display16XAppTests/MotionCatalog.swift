import AppKit
import SwiftUI
import Testing
@testable import Display16XApp
@testable import DisplayCore

/// Surfaces in motion, for videos: one picture for each step of a change a user makes, drawn
/// from the sample desk the way the render harness draws a still. `DISPLAY16X_MOTION_DIR`
/// names the folder; without it this does nothing. A motion is a run of pictures named
/// `NAME-000-LOOK.png` and on, listed in the folder's index.json under the group `NAME`.
/// `scripts/video/make-video` plays them in order.
@MainActor
@Suite(.timeLimit(.minutes(10))) struct MotionHarness {
    @Test func motions() async throws {
        guard let path = ProcessInfo.processInfo.environment["DISPLAY16X_MOTION_DIR"], !path.isEmpty else { return }
        let session = try RenderSession(directory: URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true))
        try await MotionCatalog.brightnessDrag(session)
        try MotionCatalog.brightnessKeys(session)
        try await MotionCatalog.sizeSteps(session)
        try session.writeIndex()
        #expect(!session.entries.isEmpty)
    }
}

@MainActor
enum MotionCatalog {
    /// The LG's brightness bar dragged down, then up, then let go. Values are sent while the
    /// bar moves; the last picture is after the value was read back.
    static func brightnessDrag(_ session: RenderSession) async throws {
        let desk = try await SurfaceCatalog.livedIn()
        let lg = desk.tag(SampleDesk.lgID)
        let model = PanelModel(context: desk.context)
        let layoutModel = LayoutPanelModel(context: desk.context, hotKeys: nil)
        let values = stride(from: 66, through: 36, by: -2).map { $0 } + stride(from: 38, through: 84, by: 2).map { $0 }
        for (index, percent) in values.enumerated() {
            let last = index == values.count - 1
            model.setBrightness(Double(percent) / 100, tag: lg, final: last)
            await desk.settle()
            if last { await desk.idle() }
            model.rebuild()
            try session.shoot(frame("brightness-drag", index), group: "brightness-drag", title: "Brightness dragged to \(percent)%", dumpAccessibility: false) {
                PanelView(model: model, layoutModel: layoutModel, maxHeight: 900, start: .home, openSettings: {}, quit: {})
            }
        }
        model.close()
        layoutModel.close()
    }

    /// The brightness key pressed four times: the indicator climbs one of its sixteen steps
    /// each time.
    static func brightnessKeys(_ session: RenderSession) throws {
        let tag = DisplayTag(2)
        for step in 0...4 {
            let value = Double(8 + step) / 16
            try session.shoot(frame("brightness-keys", step), group: "brightness-keys", title: "Brightness key, step \(step)", chrome: .overlay, dumpAccessibility: false) {
                IndicatorView(payload: IndicatorPayload(tag: tag, control: .brightness, value: value), name: "LG SDQHD")
            }
        }
    }

    /// The pointer over the Lenovo's text-size strip: along it to the largest text, the line
    /// under it showing the size each stop gives, back to 2560 × 1440, and a click there. The
    /// arrow is macOS's own, laid over the render; everything else is the app's.
    static func sizeSteps(_ session: RenderSession) async throws {
        let desk = try await SurfaceCatalog.livedIn()
        let lenovo = desk.tag(SampleDesk.lenovoID)
        let model = PanelModel(context: desk.context)
        defer { model.close() }
        var card = try #require(model.cards.first { $0.tag == lenovo })
        let wanted = try #require(card.strip.firstIndex { PanelText.sizeLine($0).hasPrefix("2560 × 1440") })
        // The strip inside the block: its stops share the width, with the skin's small gaps.
        let count = card.strip.count
        let left = Skin.space.xl * 2 + Skin.space.xxs
        let room = Skin.size.panelWidth - left * 2
        let stop = (room - Skin.space.xxs * CGFloat(count - 1)) / CGFloat(count) + Skin.space.xxs
        let there = stride(from: Double(count - 1), through: 0, by: -0.125).map { $0 }
        let back = stride(from: 0.125, through: Double(wanted), by: 0.125).map { $0 }
        let path = there + back + Array(repeating: Double(wanted), count: 12)
        for (index, place) in path.enumerated() {
            if index == path.count - 8 {
                await desk.send(.set, .resolution, on: lenovo, value: .mode(ModeRequest(exactly: SampleDesk.mode(2560, 1440))), options: CommandOptions(matching: .exact))
                model.rebuild()
                card = try #require(model.cards.first { $0.tag == lenovo })
            }
            let hovered = Int(place.rounded())
            let tip = CGPoint(x: left + stop * (CGFloat(place) + 0.5), y: Skin.space.xl * 2 + 20)
            let arrow = NSCursor.arrow
            try session.shoot(frame("size-steps", index), group: "size-steps", title: "The pointer on \(PanelText.sizeLine(card.strip[hovered]))", dumpAccessibility: false, active: true) {
                SkinBlock { SizeStrip(card: card, hovered: hovered) { _ in } }
                    .padding(Skin.space.xl)
                    .frame(width: Skin.size.panelWidth)
                    .background(Skin.color.canvas)
                    .overlay(alignment: .topLeading) {
                        Image(nsImage: arrow.image).offset(x: tip.x - arrow.hotSpot.x, y: tip.y - arrow.hotSpot.y)
                    }
            }
        }
    }

    static func frame(_ name: String, _ index: Int) -> String {
        name + "-" + String(format: "%03d", index)
    }
}
