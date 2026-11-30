import Foundation

/// Brightness is one scale built from parts. From 0 up to the switchover point the hardware
/// sits at its floor and software dimming does the work. From the switchover point to 1 the
/// hardware covers its range and the image is not dimmed. Values above 1 are reserved for
/// upscaling.
public struct BrightnessComposition: Sendable, Equatable {
    /// Where software dimming hands over to hardware, on the composite scale.
    public var switchover: Double
    /// The lowest hardware level, on the hardware part's own scale.
    public var hardwareFloor: Double
    public var hasHardware: Bool
    public var hasSoftware: Bool

    public init(switchover: Double, hardwareFloor: Double, hasHardware: Bool, hasSoftware: Bool) {
        self.hardwareFloor = hardwareFloor.clamped(to: 0...0.99)
        self.hasHardware = hasHardware
        self.hasSoftware = hasSoftware
        // With only one part, that part covers the whole scale.
        if !hasSoftware {
            self.switchover = 0
        } else if !hasHardware {
            self.switchover = 1
        } else {
            self.switchover = switchover.clamped(to: 0...0.95)
        }
    }

    public struct Parts: Sendable, Equatable {
        /// Hardware level 0 to 1, or nil when the display has no hardware part.
        public var hardware: Double?
        /// Software level, where 1 leaves the image untouched. Nil when there is no software part.
        public var software: Double?
        /// Reserved: the factor above 1 once upscaling exists.
        public var upscale: Double?
    }

    public var isAvailable: Bool { hasHardware || hasSoftware }

    public func split(_ composite: Double) -> Parts {
        let value = composite.clamped(to: 0...1)
        var parts = Parts(hardware: nil, software: nil, upscale: nil)
        if hasHardware {
            if value >= switchover {
                let span = 1 - switchover
                let fraction = span > 0 ? (value - switchover) / span : 1
                parts.hardware = hardwareFloor + fraction * (1 - hardwareFloor)
            } else {
                parts.hardware = hardwareFloor
            }
        }
        if hasSoftware {
            parts.software = value >= switchover || switchover == 0 ? 1 : value / switchover
        }
        return parts
    }

    /// The composite value for a pair of part values. Software dimming, when active, decides.
    public func compose(hardware: Double?, software: Double?) -> Double {
        if hasSoftware, let software, software < 1 - 0.000_5 || !hasHardware {
            return (software.clamped(to: 0...1) * switchover).clamped(to: 0...1)
        }
        guard hasHardware, let hardware else { return hasSoftware ? switchover : 0 }
        let span = 1 - hardwareFloor
        let fraction = span > 0 ? ((hardware - hardwareFloor) / span).clamped(to: 0...1) : 1
        return switchover + fraction * (1 - switchover)
    }
}

/// The reserved mapping from the brightness scale to nits, for one display: an estimate,
/// never a measurement.
///
/// Across the hardware range, a straight line from the light of white at the lowest step to
/// the maximum. Without the lowest step's light the line starts at 0, which reads low near
/// the bottom, and nothing is said at the lowest step itself. Below the switchover, software
/// dimming multiplies the picture's values by its gain, and the light falls with the gain to
/// the power of the panel's gamma.
public struct NitsScale: Sendable, Equatable {
    /// Where the maximum comes from.
    public enum Source: String, Sendable, Equatable {
        /// Entered by the user, from a data sheet or a measurement.
        case entered
        /// The maker's typical brightness for the model, from the app's list of data sheets.
        case dataSheet
        /// The monitor's EDID.
        case monitor
    }

    /// Where the light at the lowest step comes from.
    public enum LowestSource: String, Sendable, Equatable {
        /// Entered by the user.
        case entered
        /// Measured by a review of the model, from the app's data sheets.
        case measured
        /// A share of the maximum typical of measured monitors.
        case assumed
    }

    /// The share of the maximum a monitor gives at its lowest brightness step, where nothing
    /// better is known: the middle of the monitors reviews measured (DataSheets.swift). A
    /// monitor's 0% is its dimmest backlight, never darkness.
    public static let typicalLowestShare = 0.1

    /// Nits at 100% brightness.
    public var maximum: Double
    /// Nits of white at the lowest hardware step. Nil only for a scale built without one, as
    /// in a test: then nothing is said at the lowest step.
    public var minimum: Double?
    public var minimumSource: LowestSource
    public var source: Source
    /// The maker's sheet for the model, when it is listed: the maximum's source when that is
    /// `dataSheet`, and the lowest step's when that is `measured`.
    public var sheet: DataSheetEntry?
    public var composition: BrightnessComposition
    /// The gain software dimming applies at its lowest level.
    public var softwareZero: Double

    /// The usual gamma of a desktop panel.
    public static let gamma = 2.2

    public init(maximum: Double, minimum: Double? = nil, minimumSource: LowestSource = .entered, source: Source, sheet: DataSheetEntry? = nil, composition: BrightnessComposition, softwareZero: Double) {
        self.maximum = maximum
        self.minimum = minimum
        self.minimumSource = minimumSource
        self.source = source
        self.sheet = sheet
        self.composition = composition
        self.softwareZero = softwareZero
    }

    /// The estimate at a point on the composite scale, or nil when there is nothing honest to say.
    public func nits(at composite: Double) -> Double? {
        let parts = composition.split(composite)
        guard let hardware = parts.hardware, maximum > 0 else { return nil }
        if minimum == nil && hardware <= 0 { return nil }
        let low: Double = min(minimum ?? 0, maximum)
        let lit: Double = low + (maximum - low) * hardware
        let gain: Double = parts.software.map { softwareZero + $0 * (1 - softwareZero) } ?? 1
        return lit * pow(gain, NitsScale.gamma)
    }

    /// "≈ 155 nits": five-nit steps from 100, whole nits from 10, tenths below.
    public static func describe(_ nits: Double) -> String {
        let shown: String
        switch nits {
        case 100...:
            let rounded = Int((nits / 5).rounded()) * 5
            shown = rounded >= 1_000 ? "\(rounded / 1_000),\(String(format: "%03d", rounded % 1_000))" : String(rounded)
        case 10...: shown = String(Int(nits.rounded()))
        case 1...: shown = String(format: "%.1f", nits)
        default: return "< 1 nit"
        }
        return "≈ \(shown) nits"
    }
}

/// Floors that keep a display usable whatever asked for the change.
public struct BrightnessSafety: Sendable, Equatable {
    /// An automatic restore never takes software dimming below this level on the composite
    /// scale. Hardware brightness is restored exactly as it was set.
    public var restoreFloor: Double
    /// Whether zero may turn the image fully black.
    public var allowBlackAtZero: Bool
    /// True when composite zero would switch the picture off (a backlight that turns off at zero).
    public var zeroIsBlack: Bool

    public init(restoreFloor: Double, allowBlackAtZero: Bool, zeroIsBlack: Bool) {
        self.restoreFloor = restoreFloor
        self.allowBlackAtZero = allowBlackAtZero
        self.zeroIsBlack = zeroIsBlack
    }

    /// The smallest step above black that keys can land on.
    public static let interactiveMinimum = 1.0 / 64.0

    /// `softwareRange` is where software dimming ends on the composite scale. Nil for a
    /// display without it, and when the floor does not apply at this moment.
    public func clamp(_ composite: Double, origin: ChangeOrigin, softwareRange: Double? = nil) -> Double {
        let value = composite.clamped(to: 0...1)
        switch origin {
        case .restore, .startup, .sync:
            return lifted(value, softwareRange: softwareRange)
        case .automation:
            // A restore puts back a value that passed this check when it was chosen. A
            // rule's value did not, and nobody is watching it arrive. So it gets the floor
            // of a restore and, like a command, never lands on black unasked.
            let visible = zeroIsBlack && !allowBlackAtZero ? max(value, BrightnessSafety.interactiveMinimum / 4) : value
            return lifted(visible, softwareRange: softwareRange)
        case .keyboard:
            return zeroIsBlack && !allowBlackAtZero ? max(value, BrightnessSafety.interactiveMinimum) : value
        case .interface, .command, .outsideChange:
            return zeroIsBlack && !allowBlackAtZero ? max(value, BrightnessSafety.interactiveMinimum / 4) : value
        }
    }

    /// Only software dimming can leave a picture too dark to read, and only that part is
    /// lifted. A monitor's own lowest brightness is still a readable picture.
    private func lifted(_ value: Double, softwareRange: Double?) -> Double {
        guard let softwareRange, value < softwareRange else { return value }
        return max(value, min(restoreFloor, softwareRange))
    }
}

/// The logical scale behind the keys: standard and fine steps, shown as segments.
public struct StepScale: Sendable, Equatable {
    public var segments: Int
    public var fineDivisions: Int

    public init(segments: Int = 16, fineDivisions: Int = 4) {
        self.segments = segments
        self.fineDivisions = fineDivisions
    }

    public static let standard = StepScale()

    /// Moves `steps` positions along the grid. A value between two positions first snaps to
    /// the next one in the direction of travel.
    public func step(from value: Double, steps: Int, fine: Bool) -> Double {
        guard steps != 0 else { return value }
        let divisions = Double(fine ? segments * fineDivisions : segments)
        let position = value.clamped(to: 0...1) * divisions
        let epsilon = 0.000_1
        let next: Double
        if steps > 0 {
            next = (position + epsilon).rounded(.down) + Double(steps)
        } else {
            next = (position - epsilon).rounded(.up) + Double(steps)
        }
        return (next / divisions).clamped(to: 0...1)
    }

    public func filledSegments(for value: Double) -> Double {
        value.clamped(to: 0...1) * Double(segments)
    }
}
