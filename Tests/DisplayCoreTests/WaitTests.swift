import Foundation
import Testing
@testable import DisplayCore

/// The waits the other tests rely on. On 30 November 2026 a run on the CI runner held its
/// step for ten minutes with seventeen tests unfinished. One of them is explained and forced
/// here: the mode service's crash test, whose wait gave up after three seconds, so the test
/// moved the hand-held clock before the work had started waiting on it, and the work then
/// waited for a clock that nothing moved any more. Why the other sixteen never ended is not
/// known.
@Suite("Waits in the test support")
@MainActor
struct WaitTests {
    @Test("A wait on the clock that the test misses fails the test and ends, instead of holding the run")
    func missedWaitEnds() async {
        let rig = Rig()
        // Work that waits for the displays to settle, which nobody will report.
        let (work, done) = driven { [bus = rig.bus, scheduler = rig.scheduler] in
            await bus.next(within: 6, scheduler: scheduler) { $0 == .reconfigurationSettled }
        }
        await withKnownIssue("the test never moves the clock for this wait") {
            let settled = await finish(work, done: done, clock: rig.scheduler, "A wait nobody moves the clock for")
            #expect(!settled, "it ended at its own timeout")
        }
        #expect(done.value)
        #expect(rig.scheduler.now.timeIntervalSince(Date(timeIntervalSince1970: 1_800_000_000)) == 6, "the clock went as far as the timeout and no further")
    }

    @Test("A monitor's check that comes back after the old three-second limit is waited for, as at ModeServiceTests.swift:192 on the runner")
    func lateCheckAfterCrash() async {
        // The crash test of the mode service, with the Lenovo's check taking 3.2 seconds, as a
        // check does that waits that long for a thread on a busy runner. The old wait gave up
        // at three seconds, the test moved the clock, the change was undone after that, and
        // detection waited for a clock that nothing moved again.
        let defaultMode = Fixture.mode(1920, 1080, flags: [.safe, .systemDefault])
        var document = RecoveryDocument()
        document.unconfirmedModes[DisplayTag(1)] = defaultMode
        let recovery = MemoryPersistence()
        recovery.store(document)
        let rig = Rig(recoveryPersistence: recovery)
        let ddc = rig.plug(Fixture.lenovo(), current: Fixture.mode(3200, 1800))!
        ddc.beforeDetect = { try? await Task.sleep(nanoseconds: 3_200_000_000) }
        rig.coordinator.start()
        #expect(await eventually { rig.modeSystem.applied.count == 1 })
        rig.scheduler.advance(by: 1.1)
        await rig.idle()
        #expect(rig.modeSystem.current[Fixture.lenovoID]?.sameMode(as: defaultMode) == true)
        #expect(rig.recovery.document.unconfirmedModes.isEmpty)
    }
}
