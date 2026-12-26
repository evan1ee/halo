import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The signed-in account's scheduled messages (ADR-0042): hands them to the server, finds out what became of them, and never
/// hands one over twice by itself.
@MainActor @Observable
public final class ScheduledSendCoordinator {
    public typealias Sleep = @Sendable (Duration) async throws -> Void

    /// What the rest of the app does for it.
    public struct Environment {
        let markUnread: @MainActor (RoomID) async throws(HaloError) -> Void

        /// - Parameter markUnread: sets the chat's `m.marked_unread`.
        public init(markUnread: @escaping @MainActor (RoomID) async throws(HaloError) -> Void) {
            self.markUnread = markUnread
        }
    }

    public enum CancelResult: Sendable, Equatable {
        case cancelled
        case alreadySent
        /// The server doesn't have it any more and it isn't in the chat yet; the next checks tell.
        case unclear
    }

    /// Every message, soonest first.
    public private(set) var messages: [ScheduledMessage] = []
    /// `nil` where the server doesn't offer delayed events. Remembered between launches: until the server answered, holding Send would
    /// send a message that was meant for later.
    public private(set) var limits: ScheduledSendLimits?

    @ObservationIgnored private var store: (any ScheduledMessagePort)?
    @ObservationIgnored private var port: (any ScheduledSendPort)?
    @ObservationIgnored private var environment: Environment?
    /// Goes up with every account change: an answer that arrives later belongs to nobody.
    @ObservationIgnored private var generation = 0
    /// Chats open in front of the person.
    @ObservationIgnored private var reading: Set<RoomID> = []
    /// Messages a call is being made for; a check leaves them alone.
    @ObservationIgnored private var busy: Set<UUID> = []
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var timer: Task<Void, Never>?
    private let now: @Sendable () -> Date
    private let sleep: Sleep
    private let log: HaloLog?

    public init(now: @escaping @Sendable () -> Date = { Date() }, sleep: @escaping Sleep = { try await Task.sleep(for: $0) }, log: HaloLog? = nil) {
        self.now = now
        self.sleep = sleep
        self.log = log
    }

    public var isAttached: Bool { store != nil }
    /// Whether a message can be scheduled now.
    public var isAvailable: Bool { store != nil && limits != nil }

    public func messages(in room: RoomID) -> [ScheduledMessage] { messages.filter { $0.room == room } }

    public func setReading(_ room: RoomID, _ isReading: Bool) {
        if isReading { reading.insert(room) } else { reading.remove(room) }
    }

    // MARK: Account

    public func attach(store: any ScheduledMessagePort, port: any ScheduledSendPort, environment: Environment) async {
        detach()
        self.store = store
        self.port = port
        self.environment = environment
        await load()
    }

    public func detach() {
        generation += 1
        timer?.cancel()
        timer = nil
        running?.cancel()
        running = nil
        store = nil
        port = nil
        environment = nil
        messages = []
        limits = nil
        busy = []
    }

    private func load() async {
        guard let store else { return }
        let started = generation
        do {
            let loaded = try await store.all(), known = try await store.knownLimits()
            guard started == generation else { return }
            messages = loaded
            if limits == nil { limits = known }
        } catch { log?.error("scheduled messages couldn't be read", error: error) }
    }

    // MARK: Scheduling

    /// Hands a message to the server. Throws when it certainly wasn't scheduled; returns it while that is open (`.scheduling`).
    @discardableResult
    public func schedule(_ text: String, mentions: [Mention] = [], replyTo: EventID? = nil, replyToSender: UserID? = nil, in room: RoomID, at date: Date) async throws(HaloError) -> ScheduledMessage {
        guard let store, let port, let limits else { throw .unsupported("DELAYED_EVENTS") }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .invalidInput("EMPTY_MESSAGE") }
        guard limits.allows(date, now: now()) else { throw .invalidInput("SCHEDULE_DATE") }
        guard messages.count(where: \.isWaiting) < limits.maximumWaiting else { throw .invalidInput("SCHEDULE_COUNT") }
        let started = generation
        let isEncrypted = try await port.isEncrypted(room)
        guard started == generation else { throw .cancelled }
        var message = ScheduledMessage(room: room, text: text, mentions: mentions, replyTo: replyTo, replyToSender: replyToSender, isEncrypted: isEncrypted,
                                       sendAt: date, requestedAt: now())
        // Kept before it is asked for: a crash or a lost answer must not leave a message only the server knows about.
        try await store.save(message)
        guard started == generation else { throw .cancelled }
        put(message)
        busy.insert(message.id)
        let outcome = await port.schedule(message)
        guard started == generation else { throw .cancelled }
        busy.remove(message.id)
        switch outcome {
        case .accepted(let id):
            message.delayID = id
            message.state = .scheduled
            await keep(message)
        case .refused(let error):
            await drop(message.id)
            throw error
        case .unclear: log?.info("a scheduled message has no clear answer")
        }
        scheduleNextCheck()
        return message
    }

    /// Asks the server not to send it. Throws when the server can't be asked; it is then still going to be sent.
    public func cancel(_ id: UUID) async throws(HaloError) -> CancelResult {
        guard let port else { throw .storage(.unavailable) }
        if messages.first(where: { $0.id == id })?.delayID == nil { await check() }  // the server's list may have its ID by now
        guard var message = messages.first(where: { $0.id == id }) else { return .alreadySent }
        if message.isNotSent {
            await drop(id)
            return .cancelled
        }
        guard !busy.contains(id) else { return .unclear }
        guard let delayID = message.delayID else { throw .network(retryable: true) }
        let started = generation, before = message
        busy.insert(id)
        defer { if started == generation { busy.remove(id) } }
        message.state = .cancelling
        await keep(message)
        do {
            let cancelled = try await port.cancel(delayID: delayID)
            guard started == generation else { return .unclear }
            if cancelled {
                await drop(id)
                scheduleNextCheck()
                return .cancelled
            }
            guard try await port.proof(of: message, known: known(except: message)) == .sent else {
                message.state = .checking(since: now())
                if started == generation { await keep(message) }
                scheduleNextCheck()
                return .unclear
            }
            try await sent(message)
            return .alreadySent
        } catch {
            if started == generation, messages.contains(where: { $0.id == id }) { await keep(before) }
            throw error
        }
    }

    /// The server sends it right away.
    public func sendNow(_ id: UUID) async throws(HaloError) {
        guard let port, let message = messages.first(where: { $0.id == id }), let delayID = message.delayID, !busy.contains(id) else { return }
        _ = try await port.sendNow(delayID: delayID)  // gone already: the check finds out what happened
        await check()
    }

    /// Cancels everything the server is still to send, before signing out. Returns how many will be sent all the same.
    public func cancelAll() async -> Int {
        let started = generation
        await check()
        for message in messages where Self.serverMaySend(message) && message.delayID != nil {
            guard started == generation else { return 0 }
            do { _ = try await cancel(message.id) } catch {
                log?.error("a scheduled message couldn't be cancelled", error: error)
                if !error.isRetryable { continue }
                break  // the server can't be reached: every further one would wait for its own timeout
            }
        }
        return messages.count(where: Self.serverMaySend)
    }

    /// Not `.checking`: the server doesn't have those any more.
    private static func serverMaySend(_ message: ScheduledMessage) -> Bool {
        switch message.state {
        case .scheduling, .scheduled, .cancelling: true
        case .checking, .notSent: false
        }
    }

    // MARK: What became of them

    /// Launch and coming to the front: what the server offers, and what happened meanwhile.
    public func refresh() async {
        guard let port else { return }
        let started = generation
        if messages.isEmpty { await load() }
        do {
            let offered = try await port.limits()
            guard started == generation else { return }
            if limits != offered {
                limits = offered
                try await store?.keepLimits(offered)
            }
        } catch { log?.info("the server's scheduling limits couldn't be read or kept", error: error) }  // what was known stays
        await check()
    }

    /// Compares every waiting message with the server. Calls while one runs wait for that one.
    public func check() async {
        if let running { return await running.value }
        let started = generation
        let task = Task { await self.compareAll() }
        running = task
        await task.value
        guard started == generation else { return }
        running = nil
        scheduleNextCheck()
    }

    private func compareAll() async {
        guard let port, messages.contains(where: { $0.isWaiting && !busy.contains($0.id) }) else { return }
        let started = generation
        do throws(HaloError) {
            let candidates = Set(messages.filter { $0.isWaiting && !busy.contains($0.id) }.map(\.id))
            let waiting = try await port.waiting()
            for id in candidates {
                guard started == generation else { return }
                guard let message = messages.first(where: { $0.id == id }), !busy.contains(id) else { continue }
                do { try await advance(message, waiting: waiting, port: port) } catch {
                    if error.isRetryable { throw error }
                    log?.error("a scheduled message couldn't be checked", error: error)  // one chat's trouble doesn't hold up the others
                }
            }
        } catch { log?.info("scheduled messages couldn't be checked", error: error) }  // offline: nothing changes, the next check asks again
    }

    private func advance(_ message: ScheduledMessage, waiting: [WaitingDelayedEvent], port: any ScheduledSendPort) async throws(HaloError) {
        let started = generation
        var current = message
        switch ScheduledMessagePolicy.compare(message, with: waiting, known: known(except: message), now: now()) {
        case .lookUp(let missing):
            let proof = try await port.proof(of: missing, known: known(except: missing))
            guard isCurrent(message, started) else { return }
            if proof == .sent { return try await sent(missing) }
            guard let concluded = ScheduledMessagePolicy.conclude(missing, proof, now: now()) else { return await drop(message.id) }
            if concluded != message { await keep(concluded) }
            return
        case .update(let updated):
            current = updated
            await keep(updated)
        case .unchanged: break
        }
        guard let delayID = current.delayID else { return }
        if current.state == .cancelling {
            // Halo ended while cancelling. Asking again is harmless.
            if try await port.cancel(delayID: delayID), isCurrent(current, started) { await drop(current.id) }
        } else if !current.isEncrypted, try await port.isEncrypted(current.room), isCurrent(current, started) {
            // It would go out readable by the server in a chat that isn't any more.
            if try await port.cancel(delayID: delayID), isCurrent(current, started) {
                current.state = .notSent(.chatNowEncrypted)
                await keep(current)
            }
        }
    }

    /// Nothing else dealt with the message while a check waited for the server.
    private func isCurrent(_ message: ScheduledMessage, _ started: Int) -> Bool {
        started == generation && !busy.contains(message.id) && messages.contains(message)
    }

    /// It is in the chat. Its row goes last, so that a failure before leaves something to try again with.
    private func sent(_ message: ScheduledMessage) async throws(HaloError) {
        guard let port, let environment else { return }
        let started = generation
        // Rule E1b takes an own latest message for having read the chat; one that sent itself says nothing about what came before it.
        if !reading.contains(message.room) {
            do {
                if try await port.hasUnreadMessages(in: message.room), started == generation { try await environment.markUnread(message.room) }
            } catch {
                if error.isRetryable { throw error }
                log?.error("a chat couldn't be marked unread", error: error)
            }
        }
        guard started == generation else { return }
        await drop(message.id)
    }

    private func scheduleNextCheck() {
        timer?.cancel()
        timer = nil
        let current = now()
        guard port != nil, let next = ScheduledMessagePolicy.nextCheck(messages.filter { !busy.contains($0.id) }, now: current) else { return }
        let started = generation, sleep = sleep, delay = Duration.milliseconds(Int64(next.timeIntervalSince(current) * 1000))
        timer = Task { [weak self] in
            do { try await sleep(delay) } catch { return }
            guard let self, started == generation, !Task.isCancelled else { return }
            timer = nil
            await check()
        }
    }

    // MARK: Rows

    private func known(except message: ScheduledMessage) -> Set<String> {
        Set(messages.compactMap { $0.id == message.id ? nil : $0.delayID })
    }

    private func put(_ message: ScheduledMessage) {
        messages.removeAll { $0.id == message.id }
        messages.append(message)
        messages.sort { ($0.sendAt, $0.id.uuidString) < ($1.sendAt, $1.id.uuidString) }
    }

    /// Shown even when it can't be stored: the older row on disk leads to the same state again at the next check.
    private func keep(_ message: ScheduledMessage) async {
        put(message)
        do { try await store?.save(message) } catch { log?.error("a scheduled message couldn't be stored", error: error) }
    }

    private func drop(_ id: UUID) async {
        messages.removeAll { $0.id == id }
        do { try await store?.remove(id) } catch { log?.error("a scheduled message couldn't be removed", error: error) }
    }
}
