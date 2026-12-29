import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("UnsentLedger: what the send queue says about a chat's newest message")
struct UnsentLedgerTests {
    private let room = "!r:x.org"
    private let incoming = LatestMessagePreview(text: "hello", senderName: "Ann", isOwn: false)
    private let failed = SendState.failed(recoverable: false)
    private func own(_ text: String, _ state: SendState = .sending) -> LatestMessagePreview {
        LatestMessagePreview(text: text, senderName: nil, isOwn: true, sendState: state)
    }
    private func echo(_ id: String, _ text: String, failed: Bool) -> UnsentLedger.Echo {
        .init(transactionID: id, hasFailed: failed, preview: own(text))
    }
    /// A ledger after a launch that found `ids` still in the queue.
    private func relaunched(_ ids: String...) -> UnsentLedger {
        var ledger = UnsentLedger()
        for id in ids { ledger.apply(.newLocalEvent(transactionId: id), in: room) }
        ledger.isLive = true
        return ledger
    }

    @Test("relaunch: a message that failed before stays 'not sent' although an incoming message is now the SDK's latest event")
    func relaunchThenIncoming() {
        var ledger = relaunched("t1")
        #expect(ledger.needsEchoes(room), "the replayed update doesn't say whether it failed, so the echoes are read")
        #expect(ledger.resolve(incoming, in: room) == incoming, "nothing is claimed before they are")
        ledger.setEchoes([echo("t1", "lost?", failed: true)], in: room)
        #expect(ledger.resolve(incoming, in: room) == own("lost?", failed))
        #expect(ledger.resolve(nil, in: room) == own("lost?", failed))
        #expect(ledger.resolve(incoming, in: "!other:x.org") == incoming)
    }

    @Test("relaunch: a message still waiting shows as unsent; once sent or cancelled the chat's newest message is back")
    func relaunchThenSent() {
        for leaving in [RoomSendQueueUpdate.sentEvent(transactionId: "t1", eventId: "$e"), .cancelledLocalEvent(transactionId: "t1")] {
            var ledger = relaunched("t1")
            ledger.setEchoes([echo("t1", "queued", failed: false)], in: room)
            #expect(ledger.resolve(incoming, in: room) == own("queued"))
            ledger.apply(leaving, in: room)
            #expect(ledger.resolve(incoming, in: room) == incoming)
            #expect(!ledger.needsEchoes(room), "the timeline is let go")
            ledger.setEchoes([echo("t1", "queued", failed: true)], in: room)
            #expect(ledger.resolve(incoming, in: room) == incoming, "a late update of that timeline changes nothing")
        }
    }

    @Test("a failure blocks what was written after it, so the newest unsent message is shown as not sent")
    func failureBlocksLater() {
        var ledger = relaunched("t1")
        ledger.apply(.newLocalEvent(transactionId: "t2"), in: room)
        ledger.setEchoes([echo("t1", "first", failed: true), echo("t2", "second", failed: false)], in: room)
        #expect(ledger.resolve(own("second"), in: room) == own("second", failed))
        ledger.apply(.cancelledLocalEvent(transactionId: "t1"), in: room)
        #expect(ledger.resolve(own("second"), in: room) == own("second"), "the failed one is gone, the other goes out")
    }

    @Test("a retry after a relaunch is on its way again, although the SDK's stored latest event still says it can't be sent")
    func retryAfterRelaunch() {
        var ledger = relaunched("t1")
        ledger.setEchoes([echo("t1", "hi", failed: true)], in: room)
        #expect(ledger.resolve(own("hi", failed), in: room) == own("hi", failed))
        ledger.apply(.retryEvent(transactionId: "t1"), in: room)
        ledger.setEchoes([echo("t1", "hi", failed: false)], in: room)
        #expect(ledger.resolve(own("hi", failed), in: room) == own("hi"))
    }

    @Test("a send in this run follows the SDK's latest event; a timeline is needed only after an error")
    func sendInThisRun() {
        var ledger = relaunched()
        ledger.apply(.newLocalEvent(transactionId: "t1"), in: room)
        #expect(!ledger.needsEchoes(room))
        #expect(ledger.resolve(own("hi"), in: room) == own("hi"))
        ledger.apply(.sendError(transactionId: "t1", error: .genericApiError(msg: "offline"), isRecoverable: true), in: room)
        #expect(ledger.needsEchoes(room))
        ledger.setEchoes([echo("t1", "hi", failed: false)], in: room)
        #expect(ledger.resolve(incoming, in: room) == own("hi"), "the SDK doesn't follow rooms no sync has named, as after an offline launch")
    }

    @Test("what the SDK still calls unsent is confirmed when the queue sent it, and never passes for sent when it was cancelled")
    func queueIsAhead() {
        var ledger = relaunched("t1")
        ledger.apply(.sentEvent(transactionId: "t1", eventId: "$e"), in: room)
        #expect(ledger.resolve(own("hi"), in: room) == own("hi", .sent))
        ledger = relaunched("t1")
        ledger.apply(.cancelledLocalEvent(transactionId: "t1"), in: room)
        #expect(ledger.resolve(own("hi", failed), in: room) == nil)
        #expect(relaunched().resolve(own("hi", failed), in: room) == nil, "cancelled in an earlier run")
    }

    @Test("until the queue has been read the SDK's latest event stands")
    func notLive() {
        #expect(UnsentLedger().resolve(own("hi", failed), in: room) == own("hi", failed))
    }

    @Test("a change on this device rebuilds only that room, without counting as a sync response")
    func localChangePlan() async {
        let coalescer = MatrixRoomListPort.EventCoalescer()
        coalescer.enqueueLocalChange(room)
        coalescer.finish()
        let batch = await coalescer.next()
        #expect(batch == .init(changed: [room]))
        #expect(batch.map { MatrixRoomListPort.rebuildPlan(batch: $0, hasBaseline: true) } == .incremental([room]))
    }
}
