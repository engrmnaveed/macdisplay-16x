import Foundation

// Brightness in nits: an estimate above the brightness bar, from the maximum the user enters,
// the maker's data sheet (DataSheets.swift) or the monitor's EDID, and the light at the lowest
// step the user enters, a review measured, or a tenth of the maximum. The mapping is
// `NitsScale`, in Brightness.swift. Both values the user enters are settings of the display
// record.

extension FeatureID {
    public static let nitsMaximum = FeatureID(rawValue: "nitsMaximum")
    public static let nitsMinimum = FeatureID(rawValue: "nitsMinimum")
}

extension FeatureRegistry {
    /// The two values the estimate in nits is built from.
    public static let nitsFeatures: [FeatureDescriptor] = [
        FeatureDescriptor(.nitsMaximum, title: "Nits at 100%", summary: "The monitor's brightness at 100%, in nits, for the estimate above the brightness bar. none goes back to the maker's data sheet or what the monitor reports.",
                          kind: .choice, operations: [.get, .set]),
        FeatureDescriptor(.nitsMinimum, title: "Nits at the lowest step", summary: "The light of white at the monitor's lowest brightness step, in nits. none goes back to a review's measurement of the model, or a tenth of the maximum.",
                          kind: .choice, operations: [.get, .set]),
    ]

    /// Every feature up to the skin, and the values for nits.
    public static let withNits: FeatureRegistry = {
        var registry = FeatureRegistry.withSkin
        for feature in nitsFeatures { registry.register(feature) }
        return registry
    }()

    /// How to write the two values, for `display16x help`.
    public static let nitsUsage: [FeatureID: FeatureUsage] = [
        .nitsMaximum: FeatureUsage(
            values: "a number of nits from 1 to 10000, from the monitor's data sheet, or none to go back to the figure Display 16X knows from the maker's data sheet or the monitor. Without any, no estimate is shown",
            example: "display16x set nitsMaximum 350 --tag 1"
        ),
        .nitsMinimum: FeatureUsage(
            values: "a number of nits below the maximum, measured or from the data sheet, or none to go back to a review's measurement of the model, or else a tenth of the maximum, typical of measured monitors",
            example: "display16x set nitsMinimum 40 --tag 1"
        ),
    ]

    /// Help for any feature, the values for nits included.
    public func helpWithNits(for id: FeatureID) -> String? {
        if let usage = FeatureRegistry.nitsUsage[id] {
            guard let text = help(for: id) else { return nil }
            let lines = text.components(separatedBy: "\n").filter { !$0.hasPrefix("  Values:") }
            return (lines.prefix(4) + ["  Values: \(usage.values)", "  Example: \(usage.example)"] + lines.dropFirst(4)).joined(separator: "\n")
        }
        return helpWithSkin(for: id)
    }
}

/// Carries out the two features for the engine: the display's page, the command line and
/// links all set them through here.
@MainActor
public final class NitsCommands: CommandExtension {
    private let registry: DisplayRegistry
    private let settings: SettingsStore
    private let controls: ControlService

    /// Above this, a number is a typing error rather than a monitor.
    public static let largest = 10_000.0

    public init(registry: DisplayRegistry, settings: SettingsStore, controls: ControlService) {
        self.registry = registry
        self.settings = settings
        self.controls = controls
    }

    public func execute(_ command: Command, feature: FeatureDescriptor, engine: CommandEngine) async -> CommandResult? {
        guard feature.id == .nitsMaximum || feature.id == .nitsMinimum else { return nil }
        guard let selector = command.selector else { return .failure("\(feature.id) needs a display. Name one by tag, name, UUID, main, pointer, focused or all") }
        let tags: [DisplayTag]
        switch registry.resolve(selector, context: engine.selectorContext) {
        case .success(let found): tags = found
        case .failure(let error): return .failure(error.reason)
        }
        var wanted: Double??
        if command.operation == .set {
            guard case .choice(let text)? = command.value else { return .failure("\(feature.id) needs a number of nits, or none") }
            switch NitsCommands.parse(text) {
            case .success(let value): wanted = .some(value)
            case .failure(let refusal): return .failure(refusal.reason)
            }
        }
        return CommandResult(entries: tags.map { result(feature.id, tag: $0, set: wanted) })
    }

    /// A number of nits, or nil for `none`.
    public static func parse(_ text: String) -> Result<Double?, Refusal> {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        if ["", "none", "off", "clear"].contains(trimmed) { return .success(nil) }
        let digits = trimmed.hasSuffix("nits") ? String(trimmed.dropLast(4)).trimmingCharacters(in: .whitespaces) : trimmed
        guard let value = Double(digits.replacingOccurrences(of: ",", with: "")), value.isFinite else {
            return .failure(Refusal("\"\(text)\" is not a number of nits"))
        }
        guard value > 0, value <= largest else { return .failure(Refusal("a number of nits from 1 to \(Int(largest))")) }
        return .success(value)
    }

    private func result(_ feature: FeatureID, tag: DisplayTag, set wanted: Double??) -> DisplayResult {
        let name = registry.record(for: tag)?.displayName ?? "Unknown display"
        func failed(_ detail: String) -> DisplayResult { DisplayResult(tag: tag, name: name, outcome: .failed, detail: detail) }
        guard registry.record(for: tag)?.kind == .external else { return failed("nits are estimated for external monitors only") }
        if let wanted {
            let maximum: Double? = feature == .nitsMaximum ? wanted : controls.nitsScale(for: tag)?.maximum ?? settings.effective(tag).nitsMaximum
            if feature == .nitsMinimum, let low = wanted {
                guard let maximum else { return failed("enter the maximum first: the lowest step is measured against it") }
                guard low < maximum else { return failed("the lowest step has to be below the maximum, \(Int(maximum)) nits") }
            }
            settings.updateRecord(tag) { record in
                if feature == .nitsMaximum { record.display.nitsMaximum = wanted } else { record.display.nitsMinimum = wanted }
            }
            Log.core.info("\(feature) for \(tag) \(name): \(wanted.map { "\(Int($0)) nits" } ?? "cleared").")
        }
        return report(feature, tag: tag, name: name)
    }

    private func report(_ feature: FeatureID, tag: DisplayTag, name: String) -> DisplayResult {
        let effective = settings.effective(tag)
        if feature == .nitsMinimum {
            if let scale = controls.nitsScale(for: tag), let low = scale.minimum {
                return DisplayResult(tag: tag, name: name, outcome: .confirmed, actual: .number(low), detail: NitsCommands.lowestBasis(scale))
            }
            guard let low = effective.nitsMinimum else { return DisplayResult(tag: tag, name: name, outcome: .confirmed, actual: .text("not known")) }
            return DisplayResult(tag: tag, name: name, outcome: .confirmed, actual: .number(low), detail: "entered")
        }
        guard let scale = controls.nitsScale(for: tag) else {
            let reason = controls.offersNits(for: tag) ? "the monitor does not report it, and its model is not in Display 16X's data sheets. Enter it from the data sheet" : "no estimate for this display: its brightness is not set over DDC"
            return DisplayResult(tag: tag, name: name, outcome: .confirmed, actual: .text("not known"), detail: reason)
        }
        return DisplayResult(tag: tag, name: name, outcome: .confirmed, actual: .number(scale.maximum), detail: NitsCommands.basis(scale))
    }

    /// Where the light at the lowest step comes from, in a few words.
    public static func lowestBasis(_ scale: NitsScale) -> String {
        switch scale.minimumSource {
        case .entered: "entered"
        case .measured: scale.sheet.map { "measured by \($0.lowestMeasuredBy ?? "a review") for the \($0.model)" } ?? "measured by a review"
        case .assumed: "assumed: a tenth of the maximum, typical of measured monitors"
        }
    }

    /// Where the maximum comes from, in a few words: "from Lenovo's data sheet for the
    /// ThinkVision P32p-20".
    public static func basis(_ scale: NitsScale) -> String {
        switch scale.source {
        case .entered: "entered"
        case .dataSheet: scale.sheet.map { "from \($0.maker)'s data sheet for the \($0.model)" } ?? "from the maker's data sheet"
        case .monitor: "from the monitor's EDID"
        }
    }
}
