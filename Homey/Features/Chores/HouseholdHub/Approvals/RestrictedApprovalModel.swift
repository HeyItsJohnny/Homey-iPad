import Combine
import Foundation

@MainActor final class RestrictedApprovalModel: ObservableObject {
    @Published private(set) var rows: [RestrictedPendingApproval] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasLoaded = false
    @Published private(set) var processing: Set<UUID> = []
    @Published private(set) var uncertain: Set<UUID> = []
    @Published private(set) var selectedSubmissionID: UUID?
    @Published private(set) var message: String?
    @Published private(set) var timezone = "UTC"
    @Published private(set) var limitReached = false
    private(set) var context: RestrictedApprovalContext?
    private var session: HomeAdminSession?
    private weak var parent: HomeAdminAccessController?
    private var parentGeneration: UUID?
    private var cursor: RestrictedApprovalCursor?
    private var seenCursors: Set<RestrictedApprovalCursor> = []
    private var epoch = UUID(), readID = UUID()
    private var confirmedExpiry: Date?
    private var expiryTask: Task<Void, Never>?
    private let service: any RestrictedApprovalServing
    private let now: () -> Date
    private let refreshBoard: (RestrictedApprovalContext) async -> Void
    var canLoadMore: Bool { cursor != nil && !limitReached && !isLoading }
    init(service: any RestrictedApprovalServing, now: @escaping () -> Date = { Date() },
         refreshBoard: @escaping (RestrictedApprovalContext) async -> Void = { _ in }) {
        self.service = service; self.now = now; self.refreshBoard = refreshBoard
    }
    func configure(context: RestrictedApprovalContext, session: HomeAdminSession, parent: HomeAdminAccessController, generation: UUID) async {
        // A delayed UI unlock callback cannot restore protected data after a relock/reconfiguration.
        guard parent.authorizationGeneration == generation else { return }
        if let existing = self.context, existing != context, parentGeneration == generation {
            relock(); return // A different Home/account/enrollment/session cannot reuse this parent authorization.
        }
        guard parent.hasSession(session, homeID: context.homeID, generation: generation) else {
            invalidate(); parent.lock(); return
        }
        invalidate(); self.context = context; self.session = session; self.parent = parent; parentGeneration = generation
        await refresh()
    }
    func invalidate() {
        epoch = UUID(); readID = UUID(); expiryTask?.cancel(); expiryTask = nil
        rows = []; cursor = nil; seenCursors = []; isLoading = false; hasLoaded = false; processing = []; uncertain = []
        selectedSubmissionID = nil; message = nil; context = nil; session = nil; parentGeneration = nil
        parent = nil; confirmedExpiry = nil; limitReached = false; timezone = "UTC"
    }
    func refresh() async {
        // Clear protected rows before each authoritative replacement; never substitute fixtures on failure.
        guard let (context, session) = access() else { relock(); return }
        rows = []; cursor = nil; seenCursors = []; limitReached = false; hasLoaded = false; selectedSubmissionID = nil
        await read(context: context, session: session, after: nil)
    }
    func loadMore() async {
        guard canLoadMore, let cursor else { return }
        guard let (context, session) = access() else { relock(); return }
        await read(context: context, session: session, after: cursor)
    }
    private func read(context: RestrictedApprovalContext, session: HomeAdminSession, after: RestrictedApprovalCursor?) async {
        let operation = epoch, token = UUID(); readID = token; isLoading = true; message = nil
        defer { if readID == token { isLoading = false } }
        do {
            let page = try await service.page(context: context, session: session, after: after)
            guard current(operation), readID == token else { return }
            let deadline = try page.validate(context: context, session: session, after: after, now: now())
            guard Set(rows.map(\.id)).isDisjoint(with: Set(page.items.map(\.id))),
                  page.next_cursor.map({ !seenCursors.contains($0) }) ?? true,
                  rows.count + page.items.count <= 200 else { throw RestrictedApprovalError.invalidResponse }
            hasLoaded = true
            rows.append(contentsOf: page.items); cursor = page.next_cursor; timezone = page.timezone
            if let cursor { seenCursors.insert(cursor) }
            limitReached = rows.count == 200 && cursor != nil
            if limitReached { message = RestrictedApprovalError.limitReached.localizedDescription }
            // An explicit, successful refresh is required before retrying an uncertain review.
            if after == nil { uncertain = [] }
            scheduleExpiry(deadline)
        } catch {
            guard epoch == operation else { return }
            let problem = sanitized(error)
            // Any authoritative denial for this same parent authorization relocks, even if
            // a newer read won the presentation race. A new scope has a different epoch.
            if problem == .locked || problem == .wrongHome { failure(problem); return }
            guard readID == token else { return }
            failure(problem)
        }
    }
    func review(_ id: UUID, decision: RestrictedReviewDecision) async {
        guard let (context, session) = access() else { relock(); return }
        guard !processing.contains(id), !uncertain.contains(id),
              let row = rows.first(where: { $0.id == id }) else { return }
        guard !row.requires_photo else { message = RestrictedApprovalError.photoUnavailable.localizedDescription; return }
        let operation = epoch
        selectedSubmissionID = id; processing.insert(id); message = nil
        defer { if epoch == operation { processing.remove(id); if selectedSubmissionID == id { selectedSubmissionID = nil } } }
        do {
            _ = try await service.review(context: context, session: session, submission: id, decision: decision)
            guard current(operation) else { return }
            await refresh()
            guard current(operation) else { return }
            await refreshBoard(context)
        } catch {
            guard current(operation) else { return }
            let error = sanitized(error)
            if error == .locked || error == .wrongHome { failure(error); return }
            // Preserve uncertainty until a read has reconciled. No automatic review retry or point award.
            uncertain.insert(id)
            await refresh()
            guard current(operation) else { return }
            message = RestrictedApprovalError.uncertain.localizedDescription
            await refreshBoard(context)
        }
    }
    private func access() -> (RestrictedApprovalContext, HomeAdminSession)? {
        guard let context, let session, let parent, let parentGeneration,
              parent.hasSession(session, homeID: context.homeID, generation: parentGeneration),
              session.role == .owner || session.role == .admin, !session.token.isEmpty,
              session.expiresAt > now(), context.principal.authExpiresAt > now(),
              confirmedExpiry.map({ $0 > now() }) ?? true else { return nil }
        return (context, session)
    }
    private func current(_ operation: UUID) -> Bool {
        guard !Task.isCancelled, epoch == operation else { return false }
        guard access() != nil else { relock(); return false }
        return true
    }
    private func relock() { let controller = parent; invalidate(); controller?.lock() }
    private func scheduleExpiry(_ deadline: Date) {
        confirmedExpiry = min(confirmedExpiry ?? deadline, deadline)
        expiryTask?.cancel()
        let delay = max(0, confirmedExpiry!.timeIntervalSince(now())), operation = epoch
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
            guard !Task.isCancelled, let self, epoch == operation else { return }
            relock()
        }
    }
    private func failure(_ error: Error) {
        let problem = sanitized(error)
        if problem == .locked || problem == .wrongHome { relock() }
        else { rows = []; cursor = nil; selectedSubmissionID = nil; hasLoaded = false }
        message = problem.localizedDescription
    }
    private func sanitized(_ error: Error) -> RestrictedApprovalError {
        if error is DecodingError || error as? HouseholdHubError == .invalidResponse { return .invalidResponse }
        return error as? RestrictedApprovalError ?? .offline
    }
}
