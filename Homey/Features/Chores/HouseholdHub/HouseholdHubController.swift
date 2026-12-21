import Combine
import Foundation

@MainActor final class HouseholdHubController: ObservableObject, WeeklyTasksReading {
    enum Enrollment: Equatable { case needsPairing, enrolled, locked, reauthorizationRequired }
    @Published private(set) var enrollment: Enrollment = .needsPairing
    @Published private(set) var homeID: UUID?
    @Published private(set) var timezone: String?
    @Published private(set) var message: String?
    @Published private(set) var busy = false
    @Published private(set) var processing: Set<WeeklyTaskRow.ID> = []
    @Published private(set) var uncertain: Set<WeeklyTaskRow.ID> = []
    private(set) var principal: HouseholdHubPrincipal?
    @Published private(set) var familyMembers: [HouseholdHubFamilyMember] = []
    @Published private(set) var selectedFamilyMemberID: UUID?
    private(set) var board: HouseholdHubWeek?
    private var capability: HouseholdHubCapability?
    private var generation: UUID?
    private var epoch = UUID(), readID = UUID()
    var enrollmentGeneration: UUID { epoch }
    private var requiresClear = false
    private var expirationTask: Task<Void, Never>?
    private let transport: any HouseholdHubTransport
    private let store: any HouseholdHubCapabilityStoring
    private let now: () -> Date
    init(transport: any HouseholdHubTransport, store: any HouseholdHubCapabilityStoring, now: @escaping () -> Date = { Date() }) {
        self.transport = transport; self.store = store; self.now = now
    }
    func bind(_ next: HouseholdHubPrincipal?, generation: UUID, expectedHome: UUID? = nil) throws {
        if let old = principal, let next, old.sameSession(as: next), self.generation == generation {
            principal = next
            armExpiration()
            if let expectedHome, let homeID, expectedHome != homeID { forget(); throw HouseholdHubError.wrongHome }
            return
        }
        let incompatible = principal != nil
        resetMemory(); self.generation = generation; principal = next
        if incompatible || next == nil || requiresClear { try clearStorage() }
        guard let next else { return }
        do {
            guard let saved = try store.restore(principal: next) else { return }
            try saved.validate(principal: next, now: now())
            if let expectedHome, saved.homeID != expectedHome { throw HouseholdHubError.wrongHome }
            accept(saved)
        } catch let error as HouseholdHubError {
            if error != .storageLocked { try? clearStorage() }
            enrollment = .locked; message = error.localizedDescription
            throw error
        }
    }
    func claim(code: String, expectedHome: UUID? = nil) async {
        guard !busy, let principal else { return }
        busy = true; let requestEpoch = epoch
        defer { if epoch == requestEpoch { busy = false } }
        do {
            guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw HouseholdHubError.invalidResponse }
            let data = try await transport.send(.claim(code: .init(value: code)), principal: principal)
            try current(requestEpoch, principal)
            let result: HouseholdHubClaim = try one(data)
            if let expectedHome, result.home_id != expectedHome { throw HouseholdHubError.wrongHome }
            let record = HouseholdHubCapability(principal: principal, homeID: result.home_id,
                token: .init(value: result.capability_token), issuedAt: now(), expiresAt: try HouseholdHubDate.timestamp(result.expires_at))
            try record.validate(principal: principal, now: now())
            try store.save(record); accept(record); message = nil
        } catch {
            guard epoch == requestEpoch else { return }
            // Claim may have consumed the one-use code. Never replay it automatically.
            forget(); enrollment = .reauthorizationRequired
            message = HouseholdHubError.reauthorizationRequired.localizedDescription
        }
    }
    func rotate() async {
        guard !busy else { return }
        let requestEpoch = epoch
        do {
            let (principal, old) = try access()
            busy = true
            defer { if epoch == requestEpoch { busy = false } }
            let data = try await transport.send(.rotate(capability: old.token), principal: principal)
            try current(requestEpoch, principal)
            let result: HouseholdHubRotation = try one(data)
            let expiration = try HouseholdHubDate.timestamp(result.expires_at)
            guard expiration == old.expiresAt, result.capability_token != old.token.value else { throw HouseholdHubError.invalidResponse }
            let replacement = HouseholdHubCapability(principal: principal, homeID: old.homeID,
                token: .init(value: result.capability_token), issuedAt: old.issuedAt, expiresAt: expiration)
            try replacement.validate(principal: principal, now: now())
            try store.save(replacement)
            epoch = UUID(); readID = UUID(); familyMembers = []; selectedFamilyMemberID = nil; board = nil; busy = false
            accept(replacement)
        } catch {
            guard epoch == requestEpoch else { return }
            forget(); enrollment = .reauthorizationRequired; message = HouseholdHubError.reauthorizationRequired.localizedDescription
        }
    }
    func lock() async {
        let capturedPrincipal = principal, captured = capability
        forget() // Clear before network. Cancellation cannot undo a committed remote operation.
        guard let capturedPrincipal, let captured else { return }
        _ = try? await transport.send(.lock(capability: captured.token), principal: capturedPrincipal)
    }
    func revokeAndForget() {
        let capturedPrincipal = principal, captured = capability
        forget()
        guard let capturedPrincipal, let captured else { return }
        Task { _ = try? await transport.send(.lock(capability: captured.token), principal: capturedPrincipal) }
    }
    func forget() {
        resetMemory(); try? clearStorage(); enrollment = .locked
    }
    func background() {
        // Keep only the device-only record for compatible foreground restoration. No usable secret or board in memory.
        resetMemory(); enrollment = .locked
    }
    func bootstrap() async throws {
        let calendarWeek = try WeeklyTasksWeek(containing: now(), timezone: "UTC")
        // The claim response has no timezone. Obtain it from the board, then the normal
        // weekly model selects Today and reads the correct household-local Monday.
        _ = try await read(monday: HouseholdHubDate.string(calendarWeek.start, calendar: calendarWeek.calendar))
    }
    func load(scope: WeeklyTasksScope, week: WeeklyTasksWeek) async throws -> WeeklyTasksSnapshot {
        guard let principal, scope.userID == principal.userID, scope.homeID == homeID,
              week.calendar.timeZone.identifier == timezone else { throw HouseholdHubError.stale }
        let response = try await read(monday: HouseholdHubDate.string(week.start, calendar: week.calendar))
        guard response.timezone == scope.timezone else { throw HouseholdHubError.stale }
        let snapshot = try response.snapshot()
        guard FamilyMembersActivation.backendInstalled else { return snapshot }
        let (activePrincipal, record) = try access(), requestEpoch = epoch, requestedRead = readID
        do {
            let data = try await transport.send(.familyMembers(capability: record.token), principal: activePrincipal)
            try current(requestEpoch, activePrincipal)
            guard readID == requestedRead, data.count <= 2_500_000 else { throw HouseholdHubError.stale }
            let roster = try JSONDecoder().decode(HouseholdHubFamilyRoster.self, from: data)
            try roster.validate(home: record.homeID)
            let merged = try roster.merging(snapshot)
            familyMembers = roster.members
            if let selectedFamilyMemberID, !roster.members.contains(where: { $0.id == selectedFamilyMemberID }) { self.selectedFamilyMemberID = nil }
            return merged
        } catch {
            guard epoch == requestEpoch, readID == requestedRead else { throw HouseholdHubError.stale }
            familyMembers = []; selectedFamilyMemberID = nil
            handle(error); throw sanitized(error)
        }
    }
    func selectFamilyMember(_ id: UUID?) {
        guard id == nil || familyMembers.contains(where: { $0.id == id }) else { return }
        selectedFamilyMemberID = id
    }
    private func read(monday: String) async throws -> HouseholdHubWeek {
        let requestEpoch = epoch
        let token = UUID(); readID = token
        do {
            let (principal, record) = try access()
            let data = try await transport.send(.week(capability: record.token, monday: monday), principal: principal)
            try current(requestEpoch, principal)
            guard readID == token else { throw HouseholdHubError.stale }
            let response = try JSONDecoder().decode(HouseholdHubWeek.self, from: data)
            try response.validate(home: record.homeID, monday: monday)
            _ = try response.snapshot()
            board = response; timezone = response.timezone; uncertain = []; message = nil
            return response
        } catch {
            guard epoch == requestEpoch, readID == token else { throw HouseholdHubError.stale }
            board = nil
            handle(error)
            throw sanitized(error)
        }
    }
    func complete(_ identity: WeeklyTaskRow.ID) async {
        guard !processing.contains(identity), !uncertain.contains(identity),
              let row = board?.assignments.first(where: { $0.id == identity }), (row.item_type == .task || (FamilyMembersActivation.backendInstalled && row.item_type == .chore)),
              [.assigned, .inProgress, .needsRedo].contains(row.status) else { return }
        guard !row.requires_photo else { message = HouseholdHubError.photoUnavailable.localizedDescription; return }
        let requestEpoch = epoch
        processing.insert(identity)
        defer { if epoch == requestEpoch { processing.remove(identity) } }
        do {
            let (principal, record) = try access()
            let data = try await transport.send(.complete(capability: record.token, occurrence: row.occurrence_id, assignee: row.assignee_user_id), principal: principal)
            try current(requestEpoch, principal)
            let result: HouseholdHubCompletion = try one(data)
            try result.validate(row: row)
            // Never update points or another child's state locally. Reload authoritative board.
            if let monday = board?.week_start { _ = try await read(monday: monday) }
        } catch {
            guard epoch == requestEpoch else { return }
            let failure = sanitized(error)
            if failure == .denied || failure == .expired || failure == .restrictedSessionRequired || failure == .stale {
                handle(failure); return
            }
            uncertain.insert(identity); message = HouseholdHubError.uncertain.localizedDescription
            // One reconciliation read, no automatic mutation retry. Failure leaves the row blocked.
            if let monday = board?.week_start { _ = try? await read(monday: monday) }
        }
    }
    private func accept(_ record: HouseholdHubCapability) {
        capability = record; homeID = record.homeID; enrollment = .enrolled
        armExpiration()
    }
    private func armExpiration() {
        expirationTask?.cancel()
        guard let capability, let principal else { return }
        let delay = max(0, min(capability.expiresAt, principal.authExpiresAt).timeIntervalSince(now()))
        expirationTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.forget(); self.message = HouseholdHubError.expired.localizedDescription
        }
    }
    private func access() throws -> (HouseholdHubPrincipal, HouseholdHubCapability) {
        guard !requiresClear, let principal, let capability else { throw HouseholdHubError.restrictedSessionRequired }
        try capability.validate(principal: principal, now: now())
        return (principal, capability)
    }
    private func current(_ requestEpoch: UUID, _ principal: HouseholdHubPrincipal) throws {
        try Task.checkCancellation()
        guard epoch == requestEpoch, self.principal?.sameSession(as: principal) == true else { throw HouseholdHubError.stale }
        guard self.principal!.authExpiresAt > now() else { throw HouseholdHubError.expired }
    }
    private func resetMemory() {
        epoch = UUID(); readID = UUID(); expirationTask?.cancel(); expirationTask = nil
        capability = nil; homeID = nil; timezone = nil; board = nil; familyMembers = []; selectedFamilyMemberID = nil; processing = []; uncertain = []
        principal = nil; generation = nil; busy = false; message = nil
    }
    private func clearStorage() throws {
        requiresClear = true
        try store.clear()
        requiresClear = false
    }
    private func handle(_ error: Error) {
        let failure = sanitized(error)
        if [.denied, .expired, .restrictedSessionRequired, .wrongHome].contains(failure) { forget() }
        message = failure.localizedDescription
    }
    private func sanitized(_ error: Error) -> HouseholdHubError { error as? HouseholdHubError ?? .offline }
    private func one<T: Decodable>(_ data: Data) throws -> T {
        let rows = try JSONDecoder().decode([T].self, from: data)
        guard rows.count == 1, let row = rows.first else { throw HouseholdHubError.invalidResponse }
        return row
    }
}
