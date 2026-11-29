import DDC
import DisplayCore
import Foundation
import Testing
@testable import DisplaySystem

/// One AV service as macOS hands it out. It reaches the monitor until macOS makes a new
/// one, and from then on every send to it fails with the error for a port that is gone.
final class FakeChannel: DisplayChannel, @unchecked Sendable {
    let identity: UInt64
    let location = "dcpext0"
    private let lock = NSLock()
    private let monitor: ScriptedMonitor
    private var _alive = true
    private var _writes = 0
    private var _reads = 0
    private var _refused = 0

    init(identity: UInt64, monitor: ScriptedMonitor) {
        self.identity = identity
        self.monitor = monitor
    }

    func kill() { lock.withLock { _alive = false } }
    /// I2C writes and reads that reached the monitor through this channel.
    var writes: Int { lock.withLock { _writes } }
    var reads: Int { lock.withLock { _reads } }
    /// Sends that met the dead channel.
    var refused: Int { lock.withLock { _refused } }

    private var isAlive: Bool {
        lock.withLock {
            if !_alive { _refused += 1 }
            return _alive
        }
    }

    func write(chipAddress: UInt8, dataAddress: UInt8, bytes: [UInt8]) -> Int32 {
        guard isAlive else { return I2CError.portGone }
        do {
            try monitor.write(chipAddress: chipAddress, dataAddress: dataAddress, bytes: bytes)
            lock.withLock { _writes += 1 }
            return 0
        } catch {
            return (error as? I2CError)?.code ?? -1
        }
    }

    func read(chipAddress: UInt8, dataAddress: UInt8, length: Int) -> (status: Int32, bytes: [UInt8]) {
        guard isAlive else { return (I2CError.portGone, []) }
        do {
            let bytes = try monitor.read(chipAddress: chipAddress, dataAddress: dataAddress, length: length)
            lock.withLock { _reads += 1 }
            return (0, bytes)
        } catch {
            return ((error as? I2CError)?.code ?? -1, [])
        }
    }
}

/// What the system would answer when asked for the channels again, and how often it was asked.
final class FakeSystemChannels: @unchecked Sendable {
    private let lock = NSLock()
    private var _offered: [SystemDisplayID: any DisplayChannel] = [:]
    private var _lookups = 0
    private var _onMainThread = false

    var offered: [SystemDisplayID: any DisplayChannel] {
        get { lock.withLock { _offered } }
        set { lock.withLock { _offered = newValue } }
    }

    var lookups: Int { lock.withLock { _lookups } }
    var lookedUpOnMainThread: Bool { lock.withLock { _onMainThread } }

    func lookup() -> [SystemDisplayID: any DisplayChannel] {
        lock.withLock {
            _lookups += 1
            if Thread.isMainThread { _onMainThread = true }
            return _offered
        }
    }
}

/// Keeps the log lines that name one monitor. The log's own history is shared by every
/// test in the process and is bounded, so a test reads its lines from here.
final class LogCapture: LogSink, @unchecked Sendable {
    private let lock = NSLock()
    private let marker: String
    private var kept: [LogEntry] = []

    init(marker: String) {
        self.marker = marker
        LogCenter.shared.add(sink: self)
    }

    func write(_ entry: LogEntry) {
        guard entry.message.contains(marker) else { return }
        lock.withLock { kept.append(entry) }
    }

    var entries: [LogEntry] { lock.withLock { kept } }
}

@Suite("A controller follows its display's current channel")
struct ChannelRenewalTests {
    let display = SystemDisplayID(2)

    private struct Rig {
        var monitor: ScriptedMonitor
        var first: FakeChannel
        var system: FakeSystemChannels
        var channels: DisplayChannels
        var controller: DDCDisplayController
    }

    /// A monitor on one display, with the channel the inventory found at start.
    private func makeRig(style: ScriptedMonitor.Style = .standard, name: String = "#1 Test Monitor") -> Rig {
        let monitor = ScriptedMonitor(style: style, values: [0x10: 75, 0x12: 70, 0x62: 30])
        let first = FakeChannel(identity: 0x100, monitor: monitor)
        let system = FakeSystemChannels()
        let channels = DisplayChannels(lookup: { system.lookup() })
        channels.replaceAll(with: [display: first])
        var tuning = DDCTuning(settings: nil, vendor: nil, product: nil)
        tuning.minimumWriteIntervalMilliseconds = 0
        let controller = DDCDisplayController(channels: channels, display: display, tuning: tuning, label: "test", name: name, clock: InstantClock())
        return Rig(monitor: monitor, first: first, system: system, channels: channels, controller: controller)
    }

    @Test("A display that keeps its system display id across a wake uses the new service, with what the probe learned")
    func replacedAtWake() async {
        let rig = makeRig()
        let detection = await rig.controller.detect()
        #expect(detection.outcome == .working)
        #expect(await rig.controller.write(.hardwareBrightness, raw: 60, access: .standard) == .written)
        let writesBefore = rig.first.writes

        // Sleep: macOS makes a new service for the same display. The topology read after
        // wake hands it to the inventory, and the controller is not rebuilt.
        rig.first.kill()
        let second = FakeChannel(identity: 0x200, monitor: rig.monitor)
        rig.channels.replaceAll(with: [display: second])

        #expect(await rig.controller.write(.hardwareBrightness, raw: 40, access: .standard) == .written)
        #expect(rig.monitor.value(0x10) == 40)
        #expect(second.writes > 0)
        #expect(second.reads == 0, "no probe and no read that was not asked for")
        #expect(rig.first.writes == writesBefore && rig.first.refused == 0, "the old service is never tried again")
        #expect(rig.system.lookups == 0, "the refresh at wake was enough")
        #expect(await rig.controller.read(.hardwareBrightness, access: .standard) == .success(RawReading(value: 40, maximum: 100)))
    }

    @Test("A service that dies with no topology change is renewed by the send that finds it gone, off the main thread")
    @MainActor
    func renewedOnSend() async {
        let rig = makeRig()
        #expect(await rig.controller.write(.hardwareBrightness, raw: 60, access: .standard) == .written)
        rig.first.kill()
        let second = FakeChannel(identity: 0x200, monitor: rig.monitor)
        rig.system.offered = [display: second]

        #expect(await rig.controller.write(.hardwareBrightness, raw: 35, access: .standard) == .written)
        #expect(rig.monitor.value(0x10) == 35)
        #expect(rig.system.lookups == 1)
        #expect(!rig.system.lookedUpOnMainThread)
        #expect(second.reads == 0, "no probe")
        #expect(rig.channels.channel(for: display)?.identity == 0x200, "later commands start on the new one")

        #expect(await rig.controller.read(.contrast, access: .standard) == .success(RawReading(value: 70, maximum: 100)))
        #expect(rig.system.lookups == 1, "a working channel is not looked up again")
    }

    @Test("When the renewal finds nothing, the failure is words the user can act on, after one lookup")
    func nothingToRenew() async {
        let log = LogCapture(marker: "#7 Lost Monitor")
        let rig = makeRig(name: "#7 Lost Monitor")
        rig.first.kill()
        let outcome = await rig.controller.write(.hardwareBrightness, raw: 35, access: .standard)
        #expect(outcome == .failed(.unavailable(DDCDisplayController.lostChannelReason)))
        #expect(rig.system.lookups == 1, "one renewal for one command")
        #expect(rig.monitor.value(0x10) == 75)

        guard case .failed(let failure) = outcome else { return }
        #expect(failure.reason.hasPrefix("Display 16X lost its control channel to this monitor"))
        #expect(!failure.reason.contains("0x"), "the code belongs in the log")
        #expect(log.entries.contains { $0.level == .error && $0.message.contains("write failed with 0x10000003") })
        #expect(!log.entries.contains { $0.message.contains("Renewed it") })
    }

    @Test("When the renewed service is gone as well, the same words, and still one lookup")
    func renewedAndStillGone() async {
        let rig = makeRig()
        rig.first.kill()
        let second = FakeChannel(identity: 0x200, monitor: rig.monitor)
        second.kill()
        rig.system.offered = [display: second]
        #expect(await rig.controller.read(.hardwareBrightness, access: .standard) == .failure(.unavailable(DDCDisplayController.lostChannelReason)))
        #expect(rig.system.lookups == 1)
        #expect(rig.first.refused == 1, "the dead service gets one send")
        #expect(second.refused == 1 + DDCTuning().retryCount, "the send after the renewal, then the bounded retries")
    }

    @Test("A renewal is written to the log as a notice, and so is a channel macOS replaced")
    func logged() async {
        let log = LogCapture(marker: "#8 Renewed Monitor")
        let replacements = LogCapture(marker: "0xabc1 with 0xabc2")
        let rig = makeRig(name: "#8 Renewed Monitor")
        rig.first.kill()
        rig.system.offered = [display: FakeChannel(identity: 0xABC1, monitor: rig.monitor)]
        #expect(await rig.controller.write(.hardwareBrightness, raw: 35, access: .standard) == .written)
        #expect(log.entries.contains { $0.level == .notice && $0.message.contains("write failed with 0x10000003") && $0.message.contains("Renewed it") && $0.message.contains("0xabc1") })

        rig.channels.replaceAll(with: [display: FakeChannel(identity: 0xABC2, monitor: rig.monitor)])
        #expect(replacements.entries.contains { $0.level == .notice && $0.message.contains("replaced its control channel") })
    }

    @Test("An ordinary failure is not a lost channel: nothing is looked up, and it keeps its own words")
    func ordinaryFailure() async {
        let rig = makeRig(style: .broken)
        if case .failed(.transport) = await rig.controller.write(.hardwareBrightness, raw: 10, access: .standard) {} else { Issue.record("expected a transport failure") }
        #expect(rig.system.lookups == 0)

        let silent = makeRig(style: .silent)
        #expect(await silent.controller.read(.hardwareBrightness, access: .standard) == .failure(.noReply))
        #expect(silent.system.lookups == 0)
    }

    @Test("A probe that meets a lost channel reports no channel, never a monitor without controls")
    func detectionOnLostChannel() async {
        let rig = makeRig()
        rig.first.kill()
        #expect(await rig.controller.detect().outcome == .noChannel)
    }

    @Test("A renewal that finds nothing leaves the list alone, so a channel the topology read put there meanwhile is kept")
    func failedRenewalKeepsTheList() async {
        let rig = makeRig()
        rig.first.kill()
        #expect(rig.channels.renew(display) == nil)
        #expect(rig.channels.channel(for: display)?.identity == 0x100)

        // The wake's topology read hands over the new service while a renewal finds nothing.
        let second = FakeChannel(identity: 0x200, monitor: rig.monitor)
        rig.channels.replaceAll(with: [display: second])
        #expect(rig.channels.renew(display) == nil)
        #expect(rig.channels.channel(for: display)?.identity == 0x200)
        #expect(await rig.controller.write(.hardwareBrightness, raw: 35, access: .standard) == .written)
        #expect(rig.system.lookups == 2, "the write itself needed none")
    }

    @Test("A display with no channel in the list fails as lost, and is found by the next send once macOS offers one")
    func channelAppearsLater() async {
        let rig = makeRig()
        rig.channels.replaceAll(with: [:])
        #expect(await rig.controller.write(.hardwareBrightness, raw: 35, access: .standard) == .failed(.unavailable(DDCDisplayController.lostChannelReason)))
        rig.system.offered = [display: FakeChannel(identity: 0x300, monitor: rig.monitor)]
        #expect(await rig.controller.write(.hardwareBrightness, raw: 35, access: .standard) == .written)
        #expect(rig.monitor.value(0x10) == 35)
    }
}
