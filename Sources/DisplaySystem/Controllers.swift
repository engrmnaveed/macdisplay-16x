import DDC
import DisplayCore
import DisplayPrivate
import Foundation
import IOKit

/// One display's I2C channel as the system hands it out: an AV service in the app, a fake in tests.
public protocol DisplayChannel: Sendable {
    /// Tells a channel from its replacement. macOS makes a new one when it rebuilds a display's link.
    var identity: UInt64 { get }
    /// The display pipeline the channel belongs to, for log lines.
    var location: String { get }
    func write(chipAddress: UInt8, dataAddress: UInt8, bytes: [UInt8]) -> Int32
    func read(chipAddress: UInt8, dataAddress: UInt8, length: Int) -> (status: Int32, bytes: [UInt8])
}

extension AVService: DisplayChannel {
    public var identity: UInt64 { registryID }
}

/// The current channel of each external display.
///
/// macOS can replace a display's AV service while the display keeps its place, across sleep
/// for one, and the old service then fails every send. So no controller keeps a channel. The
/// inventory puts the current ones here at every topology read, which runs at start, after
/// a reconfiguration and after wake, and a transport asks here each time it sends. Nothing
/// here runs on its own: a channel is looked up again only when a send finds it gone.
public final class DisplayChannels: @unchecked Sendable {
    public typealias Lookup = @Sendable () -> [SystemDisplayID: any DisplayChannel]

    private let lock = NSLock()
    private var channels: [SystemDisplayID: any DisplayChannel] = [:]
    private let lookup: Lookup

    /// - Parameter lookup: Every external display's channel as the system offers it now.
    ///   Called on a display's queue, never on the main thread.
    public init(lookup: @escaping Lookup = { SystemDisplayInventory.currentServices() }) {
        self.lookup = lookup
    }

    public func channel(for display: SystemDisplayID) -> (any DisplayChannel)? {
        lock.withLock { channels[display] }
    }

    /// Takes the channels of a fresh topology read. A display that kept its place and got
    /// a new channel is named in the log, so a report shows when macOS replaced it.
    public func replaceAll(with current: [SystemDisplayID: any DisplayChannel]) {
        let replaced: [(display: SystemDisplayID, old: UInt64, new: any DisplayChannel)] = lock.withLock {
            let changed = current.compactMap { display, channel in
                channels[display].flatMap { $0.identity != channel.identity ? (display, $0.identity, channel) : nil }
            }
            channels = current
            return changed
        }
        for change in replaced.sorted(by: { $0.display < $1.display }) {
            Log.ddc.notice("Display \(change.display.rawValue) (\(change.new.location)): macOS replaced its control channel, registry entry \(DisplayChannels.hex(change.old)) with \(DisplayChannels.hex(change.new.identity)). Display 16X uses the new one.")
        }
    }

    /// Looks one display's channel up again, after a send found it gone. Runs on that
    /// display's queue. Returns nil when the system offers none for the display now, which
    /// happens for a moment while a display wakes. The list is then left as it is: a
    /// topology read on the main thread may have put a good channel there meanwhile, and
    /// the next command asks again in any case.
    public func renew(_ display: SystemDisplayID) -> (any DisplayChannel)? {
        guard let fresh = lookup()[display] else { return nil }
        lock.withLock { channels[display] = fresh }
        return fresh
    }

    static func hex(_ value: UInt64) -> String { "0x" + String(value, radix: 16) }
}

/// DDC's I2C transport over a display's AV service.
public struct AVServiceTransport: I2CTransport {
    private let current: @Sendable () -> (any DisplayChannel)?
    private let renewal: (@Sendable (I2CError) -> Bool)?

    /// One fixed service, for a one-off such as the probe, which starts with fresh ones.
    public init(service: AVService) {
        current = { service }
        renewal = nil
    }

    /// The display's current channel, asked for at every send. A controller built on this
    /// outlives the channel it started with.
    /// - Parameter name: Names the monitor in log lines.
    public init(channels: DisplayChannels, display: SystemDisplayID, name: String) {
        current = { channels.channel(for: display) }
        renewal = { error in
            guard let fresh = channels.renew(display) else {
                Log.ddc.error("\(name): the control channel is gone (\(error)), and macOS offers none for this display now.")
                return false
            }
            Log.ddc.notice("\(name): the control channel was gone (\(error)). Renewed it: \(fresh.location), registry entry \(DisplayChannels.hex(fresh.identity)).")
            return true
        }
    }

    public func write(chipAddress: UInt8, dataAddress: UInt8, bytes: [UInt8]) throws {
        guard let channel = current() else { throw I2CError(code: I2CError.notAttached, operation: "write") }
        let status = channel.write(chipAddress: chipAddress, dataAddress: dataAddress, bytes: bytes)
        guard status == KERN_SUCCESS else { throw I2CError(code: status, operation: "write") }
    }

    public func read(chipAddress: UInt8, dataAddress: UInt8, length: Int) throws -> [UInt8] {
        guard let channel = current() else { throw I2CError(code: I2CError.notAttached, operation: "read") }
        let result = channel.read(chipAddress: chipAddress, dataAddress: dataAddress, length: length)
        guard result.status == KERN_SUCCESS else { throw I2CError(code: result.status, operation: "read") }
        return result.bytes
    }

    public func renewConnection(after error: I2CError) -> Bool {
        renewal?(error) ?? false
    }
}

extension DDCTuning {
    /// The defaults, with what is known about the monitor and the user's own tuning on top.
    public init(settings: TransportTuningSettings?, vendor: UInt32?, product: UInt32?) {
        self = DDCQuirkTable.tuned(DDCTuning(), vendor: vendor, product: product)
        guard let settings else { return }
        if let value = settings.writeRepeatCount { writeRepeatCount = max(1, value) }
        if let value = settings.commandGapMilliseconds { commandGapMilliseconds = max(1, value) }
        if let value = settings.retryCount { retryCount = max(0, value) }
        if let value = settings.retryBackoffMilliseconds { retryBackoffMilliseconds = max(1, value) }
        if let value = settings.readDelayMilliseconds { readDelayMilliseconds = max(1, value) }
        if let value = settings.readRequestRepeatCount { readRequestRepeatCount = max(1, value) }
        if let value = settings.tolerateBadChecksum { tolerance.allowBadChecksum = value }
        if let value = settings.tolerateBadHeader { tolerance.allowBadHeader = value }
    }
}

extension ControlFailure {
    init(_ error: DDCError) {
        switch error {
        case .transport(let detail): self = .transport(detail)
        // Words the user can act on. The code is in the log.
        case .connectionLost: self = .unavailable(DDCDisplayController.lostChannelReason)
        case .noReply: self = .noReply
        case .unsupportedCode: self = .unsupported
        case .cancelled: self = .cancelled
        case .notReady: self = .noReply
        case .invalidReply, .badChecksum, .badHeader, .unstableReply: self = .invalidReply(error.summary)
        }
    }
}

/// Provides brightness, contrast, volume, mute and input over DDC.
public final class DDCDisplayController: DisplayController, @unchecked Sendable {
    public let kind = ControllerKind.ddc
    public let scheduler: DDCScheduler

    /// The standard code for each control, in the order they are probed.
    public static let codes: [(control: ControlID, code: UInt8)] = [
        (.hardwareBrightness, VCPCode.brightness),
        (.contrast, VCPCode.contrast),
        (.volume, VCPCode.volume),
        (.mute, VCPCode.mute),
        (.input, VCPCode.inputSource),
    ]

    /// What the user reads when the channel to a monitor is gone and no working one took
    /// its place. It follows the monitor's name or "because", as every failure reason does.
    /// "Try again" comes first because it is true: every command looks for the channel
    /// once more, and a display that is still waking has one a moment later.
    public static let lostChannelReason = "Display 16X lost its control channel to this monitor (try again, and if it stays, unplug the monitor and plug it in again, or quit and reopen Display 16X)"

    /// Names the monitor in log lines.
    private let name: String

    public init(scheduler: DDCScheduler, name: String = "monitor") {
        self.scheduler = scheduler
        self.name = name
    }

    /// A controller that follows the display's current channel in `channels`. It holds the
    /// display's place there and no channel of its own, so what it learned about the
    /// monitor stays when macOS replaces the channel.
    public convenience init(channels: DisplayChannels, display: SystemDisplayID, tuning: DDCTuning, label: String, name: String, clock: any DDCClock = SystemDDCClock()) {
        let transport = AVServiceTransport(channels: channels, display: display, name: name)
        self.init(scheduler: DDCScheduler(transport: transport, tuning: tuning, clock: clock, label: label), name: name)
    }

    /// The core's word for a DDC failure. A lost channel is written to the log with its code.
    private func failure(_ error: DDCError) -> ControlFailure {
        if case .connectionLost(let detail) = error {
            Log.ddc.error("\(name): no working control channel (\(detail)).")
        }
        return ControlFailure(error)
    }

    static func code(for control: ControlID) -> UInt8? {
        codes.first { $0.control == control }?.code
    }

    /// Reads each control once. A capability report is not asked for here, because many
    /// monitors accept codes they do not report, and a missing report proves nothing.
    public func detect() async -> ControllerDetection {
        var capabilities: [ControlID: ControlCapability] = [:]
        var current: [ControlID: Double] = [:]
        var quirks: Set<ReplyQuirk> = []
        var answered = 0
        var transportFailures = 0
        var silent = 0
        var notes: [String] = []
        var unanswered: Set<ControlID> = []

        for (control, code) in DDCDisplayController.codes {
            // Two codes in a row without any answer: the monitor is not listening, and the
            // rest would only take time.
            if answered == 0 && silent + transportFailures >= 2 { break }
            switch await scheduler.read(code: code) {
            case .success(let reply):
                answered += 1
                quirks.formUnion(reply.quirks)
                switch control {
                case .mute:
                    capabilities[.mute] = ControlCapability(addressing: .toggleOnly, readability: .readable, rawMinimum: 1, rawMaximum: 2)
                    current[.mute] = Double(reply.current)
                case .input:
                    // A monitor may stop answering once it shows another input, so a switch
                    // is never verified by reading back. The value in use now is still worth knowing.
                    capabilities[.input] = ControlCapability(readability: .unknown, rawMinimum: 0, rawMaximum: 255)
                    current[.input] = Double(reply.current)
                default:
                    guard reply.maximum > 0 else {
                        notes.append("\(control.rawValue) reports a maximum of zero")
                        continue
                    }
                    capabilities[control] = ControlCapability(
                        rawMinimum: 0,
                        rawMaximum: Double(reply.maximum),
                        neutral: control == .contrast ? 0.75 : nil
                    )
                    current[control] = Double(reply.current)
                }
            case .failure(.unsupportedCode):
                answered += 1
            case .failure(.transport), .failure(.connectionLost):
                transportFailures += 1
                unanswered.insert(control)
            case .failure(.cancelled):
                return ControllerDetection(outcome: .unsupported)
            case .failure:
                // No usable reply after the retries. Another program on the channel can
                // cause this, so it is not taken as the monitor lacking the control.
                silent += 1
                unanswered.insert(control)
            }
        }

        if quirks.contains(.nonStandardHeader) { notes.append("replies have a non-standard header") }
        if quirks.contains(.badChecksum) { notes.append("replies fail their checksum and are read twice") }
        if quirks.contains(.shifted) { notes.append("replies arrive shifted") }

        let outcome: DetectionOutcome
        if answered == 0 {
            outcome = transportFailures > 0 && silent == 0 ? .noChannel : .unsupported
        } else {
            outcome = capabilities[.hardwareBrightness] != nil ? .working : .limited
        }
        return ControllerDetection(outcome: outcome, capabilities: capabilities, currentRaw: current, notes: notes, unanswered: unanswered)
    }

    public func read(_ control: ControlID, access: ControlAccess) async -> Result<RawReading, ControlFailure> {
        guard let code = access.codes?.first ?? DDCDisplayController.code(for: control) else { return .failure(.unsupported) }
        switch await scheduler.read(code: code) {
        case .success(let reply):
            return .success(RawReading(value: Double(reply.current), maximum: Double(reply.maximum), notes: reply.quirks.sorted().map(\.rawValue)))
        case .failure(let error):
            return .failure(failure(error))
        }
    }

    public func write(_ control: ControlID, raw: Double, access: ControlAccess) async -> RawWriteOutcome {
        let value = UInt16(min(max(raw.rounded(), 0), 65_535))
        if control == .input && access.alternateCommand {
            return outcome(await scheduler.write(code: VCPCode.alternateInputSource, value: value, hostAddress: DDCAddress.alternateHost))
        }
        let codes: [UInt8]
        if let override = access.codes, !override.isEmpty {
            codes = override
        } else if let standard = DDCDisplayController.code(for: control) {
            codes = [standard]
        } else {
            return .failed(.unsupported)
        }
        // A code override may name several codes. Each gets the value.
        var last = RawWriteOutcome.written
        for code in codes {
            let result = await scheduler.write(code: code, value: value)
            Log.ddc.debug("\(name): write 0x\(String(code, radix: 16)) = \(value): \(result)")
            last = outcome(result)
            if case .failed = last { return last }
        }
        return last
    }

    private func outcome(_ result: DDCWriteResult) -> RawWriteOutcome {
        switch result {
        case .sent: .written
        case .superseded: .superseded
        case .failed(let error): .failed(failure(error))
        }
    }

    public func invalidate() async {
        scheduler.invalidate()
    }

    /// The input values the monitor lists in its capabilities string. A hint: a monitor
    /// may list none and still switch.
    public func reportedChoices(for control: ControlID) async -> [Int]? {
        guard control == .input, case .success(let text) = await scheduler.readCapabilities(), !text.isEmpty else { return nil }
        return DDCCapabilities(parsing: text).features[VCPCode.inputSource]?.map(Int.init)
    }
}

/// Provides brightness on built-in and Apple displays through the system's brightness service.
public final class NativeBrightnessController: DisplayController, @unchecked Sendable {
    public let kind = ControllerKind.appleNative
    private let display: UInt32

    public init(display: SystemDisplayID) {
        self.display = display.rawValue
    }

    public func detect() async -> ControllerDetection {
        guard NativeBrightness.canChange(display: display), let value = NativeBrightness.get(display: display) else {
            return ControllerDetection(outcome: .unsupported)
        }
        let capability = ControlCapability(rawMinimum: 0, rawMaximum: 1, isStepped: false)
        return ControllerDetection(outcome: .working, capabilities: [.hardwareBrightness: capability], currentRaw: [.hardwareBrightness: Double(value)])
    }

    public func read(_ control: ControlID, access: ControlAccess) async -> Result<RawReading, ControlFailure> {
        guard control == .hardwareBrightness else { return .failure(.unsupported) }
        guard let value = NativeBrightness.get(display: display) else { return .failure(.noReply) }
        return .success(RawReading(value: Double(value), maximum: 1))
    }

    public func write(_ control: ControlID, raw: Double, access: ControlAccess) async -> RawWriteOutcome {
        guard control == .hardwareBrightness else { return .failed(.unsupported) }
        return NativeBrightness.set(display: display, value: Float(raw)) ? .written : .failed(.unavailable("macOS refused the brightness change"))
    }

    public func invalidate() async {}
}

/// Builds the hardware controllers for a display from what this Mac and macOS release offer.
@MainActor
public final class SystemControllerProvider: ControllerProviding {
    private let inventory: SystemDisplayInventory

    public init(inventory: SystemDisplayInventory) {
        self.inventory = inventory
    }

    public func makeController(kind: ControllerKind, for display: DisplaySnapshot, record: DisplayRecord, settings: ControllerSettings?) -> ControllerAttachment {
        switch kind {
        case .ddc:
            guard AVServiceDirectory.isAvailable else {
                return .unavailable("This macOS release does not offer the channel DDC needs.")
            }
            guard inventory.channels.channel(for: display.systemID) != nil else {
                return .unavailable("This connection has no control channel to the monitor.")
            }
            let tuning = DDCTuning(settings: settings?.transport, vendor: display.identifiers.vendor, product: display.identifiers.model)
            return .attached(DDCDisplayController(
                channels: inventory.channels,
                display: display.systemID,
                tuning: tuning,
                label: "tag\(record.tag.rawValue)",
                name: "\(record.tag) \(record.displayName)"
            ))
        case .appleNative:
            guard NativeBrightness.isAvailable else {
                return .unavailable("This macOS release does not offer its brightness interface.")
            }
            guard NativeBrightness.canChange(display: display.systemID.rawValue) else {
                return .unavailable("macOS does not control the brightness of this display.")
            }
            return .attached(NativeBrightnessController(display: display.systemID))
        default:
            return .unavailable("\(kind.title) is not available yet.")
        }
    }
}
