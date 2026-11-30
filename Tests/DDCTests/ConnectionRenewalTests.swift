import Foundation
import Testing
@testable import DDC

/// A connection to a monitor that can stop existing, as a display's AV service does when
/// macOS makes a new one across sleep. The monitor behind it is fine all along.
final class DyingLink: I2CTransport, @unchecked Sendable {
    /// What a renewal finds: a working connection, one that is gone as well, or none.
    enum Renewal { case working, gone, none }

    private let lock = NSLock()
    private let monitor: FakeMonitor
    private var _alive = true
    private var _renewals = 0
    private var _refused = 0
    private var _renewal = Renewal.working
    private var _code = I2CError.portGone

    init(monitor: FakeMonitor) {
        self.monitor = monitor
    }

    /// The error every send gets once the connection is gone.
    var code: Int32 {
        get { lock.withLock { _code } }
        set { lock.withLock { _code = newValue } }
    }

    var renewal: Renewal {
        get { lock.withLock { _renewal } }
        set { lock.withLock { _renewal = newValue } }
    }

    func kill() { lock.withLock { _alive = false } }
    var renewals: Int { lock.withLock { _renewals } }
    /// Sends that met the dead connection.
    var refused: Int { lock.withLock { _refused } }

    private func check(_ operation: String) throws {
        try lock.withLock {
            guard !_alive else { return }
            _refused += 1
            throw I2CError(code: _code, operation: operation)
        }
    }

    func write(chipAddress: UInt8, dataAddress: UInt8, bytes: [UInt8]) throws {
        try check("write")
        try monitor.write(chipAddress: chipAddress, dataAddress: dataAddress, bytes: bytes)
    }

    func read(chipAddress: UInt8, dataAddress: UInt8, length: Int) throws -> [UInt8] {
        try check("read")
        return try monitor.read(chipAddress: chipAddress, dataAddress: dataAddress, length: length)
    }

    func renewConnection(after error: I2CError) -> Bool {
        lock.withLock {
            _renewals += 1
            switch _renewal {
            case .working:
                _alive = true
                return true
            case .gone:
                return true
            case .none:
                return false
            }
        }
    }
}

@Suite("A connection that no longer exists")
struct ConnectionRenewalTests {
    private func make() -> (scheduler: DDCScheduler, link: DyingLink, monitor: FakeMonitor, clock: FakeClock) {
        let clock = FakeClock()
        let monitor = FakeMonitor(clock: clock)
        let link = DyingLink(monitor: monitor)
        return (DDCScheduler(transport: link, clock: clock, label: "test"), link, monitor, clock)
    }

    @Test("The error codes that mean the connection is gone, and one that does not")
    func classification() {
        #expect(I2CError(code: Int32(bitPattern: 0x1000_0003), operation: "write").isConnectionGone, "the code the Lenovo's dead service gave")
        #expect(I2CError(code: I2CError.noDevice, operation: "write").isConnectionGone)
        #expect(I2CError(code: I2CError.notAttached, operation: "read").isConnectionGone)
        #expect(!I2CError(code: FakeMonitor.ordinaryFailure, operation: "write").isConnectionGone)
        #expect(!I2CError(code: -1, operation: "write").isConnectionGone)
        #expect(I2CError(code: I2CError.portGone, operation: "write").description == "write failed with 0x10000003")
    }

    @Test("A write that finds the connection gone renews it once and is sent again at once")
    func writeRenews() async {
        let (scheduler, link, monitor, clock) = make()
        #expect(await scheduler.write(code: VCPCode.brightness, value: 40) == .sent(attempts: 1))
        link.kill()
        #expect(await scheduler.write(code: VCPCode.brightness, value: 55) == .sent(attempts: 1), "the renewal is not a retry")
        #expect(link.renewals == 1)
        #expect(link.refused == 1)
        #expect(monitor.values[VCPCode.brightness] == 55)
        #expect(!clock.sleeps.contains(20), "no backoff: the monitor did nothing wrong")
        #expect(monitor.requests.isEmpty, "nothing was read to get there")
    }

    @Test("A read and a capabilities read renew the same way")
    func readsRenew() async {
        let (scheduler, link, monitor, _) = make()
        monitor.capabilities = "(prot(monitor)vcp(10 12 60(11 12)))"
        link.kill()
        guard case .success(let reply) = await scheduler.read(code: VCPCode.brightness) else {
            Issue.record("expected the read to succeed over the renewed connection"); return
        }
        #expect(reply.current == 75)
        #expect(link.renewals == 1)

        link.kill()
        #expect(await scheduler.readCapabilities() == .success(monitor.capabilities))
        #expect(link.renewals == 2, "one for each command that found it gone")
    }

    @Test("A connection that is still gone after the renewal ends the command as lost, after one renewal and the usual bounded sends")
    func stillGone() async {
        let (scheduler, link, monitor, _) = make()
        link.renewal = .gone
        link.kill()
        guard case .failed(.connectionLost(let detail)) = await scheduler.write(code: VCPCode.brightness, value: 20) else {
            Issue.record("expected the write to end as a lost connection"); return
        }
        #expect(detail == "write failed with 0x10000003")
        #expect(link.renewals == 1, "one renewal for one command, however many attempts it has")
        #expect(link.refused == 2 + DDCTuning().retryCount, "the first send, the one after the renewal, and the bounded retries")
        #expect(monitor.values[VCPCode.brightness] == 75)

        guard case .failure(.connectionLost) = await scheduler.read(code: VCPCode.brightness) else {
            Issue.record("expected the read to end as a lost connection"); return
        }
        #expect(link.renewals == 2, "the next command may renew once more")
    }

    @Test("With no connection to take, the command ends as lost and asks once")
    func nothingToRenew() async {
        let (scheduler, link, _, _) = make()
        link.renewal = .none
        link.kill()
        guard case .failed(.connectionLost) = await scheduler.write(code: VCPCode.brightness, value: 20) else {
            Issue.record("expected the write to end as a lost connection"); return
        }
        #expect(link.renewals == 1)
        #expect(DDCError.connectionLost("write failed with 0x10000003").summary == "the connection to the monitor is gone (write failed with 0x10000003)")
    }

    @Test("An ordinary failure keeps its bounded retries and never renews")
    func ordinaryFailureDoesNotRenew() async {
        let (scheduler, link, monitor, clock) = make()
        monitor.failNextWrites(2)
        #expect(await scheduler.write(code: VCPCode.brightness, value: 20) == .sent(attempts: 3))
        #expect(clock.sleeps.filter { $0 == 20 || $0 == 40 } == [20, 40])

        monitor.failNextWrites(1_000)
        guard case .failed(.transport) = await scheduler.write(code: VCPCode.brightness, value: 30) else {
            Issue.record("expected a transport failure"); return
        }
        monitor.failNextWrites(0)
        monitor.stayers(silentReads: 1_000)
        #expect(await scheduler.read(code: VCPCode.brightness) == .failure(.noReply))
        #expect(link.renewals == 0, "a monitor that fails or stays silent is not a lost connection")
    }

    @Test("A transport with one fixed connection reports it lost and is asked nothing more", arguments: [I2CError.portGone, I2CError.noDevice, I2CError.notAttached])
    func fixedConnection(code: Int32) async {
        struct Gone: I2CTransport {
            var code: Int32
            func write(chipAddress: UInt8, dataAddress: UInt8, bytes: [UInt8]) throws { throw I2CError(code: code, operation: "write") }
            func read(chipAddress: UInt8, dataAddress: UInt8, length: Int) throws -> [UInt8] { throw I2CError(code: code, operation: "read") }
        }
        let scheduler = DDCScheduler(transport: Gone(code: code), clock: FakeClock(), label: "test")
        guard case .failed(.connectionLost) = await scheduler.write(code: VCPCode.brightness, value: 20) else {
            Issue.record("expected the write to end as a lost connection"); return
        }
    }
}
