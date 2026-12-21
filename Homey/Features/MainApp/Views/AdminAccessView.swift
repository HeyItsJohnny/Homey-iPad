import SwiftUI
import Supabase
import Combine

struct HomeAdminSession: Equatable, Sendable {
    let token: String
    let adminUserID: UUID
    let role: HomeMemberRole
    let displayName: String
    let expiresAt: Date
}

enum HomeAdminAccessState: Equatable {
    case locked
    case verifying
    case unlocked(HomeAdminSession)
}

@MainActor
final class HomeAdminAccessController: ObservableObject {
    @Published private(set) var state: HomeAdminAccessState = .locked
    @Published private(set) var errorMessage: String?

    private(set) var authorizationGeneration = UUID()
    @Published private(set) var retryAfter: Date?
    private let service: any HomeAdminSessionServing
    private let lockouts: any HomeAdminLockoutStoring
    private let now: () -> Date
    private var requesterKey: String?
    private var retryTask: Task<Void, Never>?
    init(service: (any HomeAdminSessionServing)? = nil, lockouts: (any HomeAdminLockoutStoring)? = nil, now: @escaping () -> Date = { Date() }) {
        self.service = service ?? HomeAdminSessionService(); self.lockouts = lockouts ?? HomeAdminLockoutStore(); self.now = now
    }
    func scopeRequester(_ key: String?) {
        guard key != requesterKey else { return }
        lock(); requesterKey = key; restoreLockout()
    }
    private var lockoutKey: String? {
        guard let requesterKey, let scopedHomeID else { return nil }
        return "czddjigvnliclcjyxqoc.\(scopedHomeID).\(requesterKey)"
    }
    private func restoreLockout() {
        retryTask?.cancel(); retryAfter = nil
        guard let lockoutKey, let date = lockouts.deadline(key: lockoutKey), date > now() else { return }
        retryAfter = date
        let delay = max(0, date.timeIntervalSince(now()))
        retryTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) } catch { return }
            guard !Task.isCancelled, let self, self.lockoutKey == lockoutKey else { return }
            self.retryAfter = nil; self.errorMessage = nil
        }
    }
    private var scopedHomeID: UUID?
    private var expirationTask: Task<Void, Never>?
    private var unlockAttemptID: UUID?

    var isVerifying: Bool {
        state == .verifying
    }

    func scope(to homeID: UUID?) {
        guard homeID != scopedHomeID else { return }
        let revocation = revocationRequest()
        clearLocalSession()
        scopedHomeID = homeID
        restoreLockout()
        revokeIfNeeded(revocation)
    }

    func hasSession(_ session: HomeAdminSession, homeID: UUID, generation: UUID) -> Bool {
        scopedHomeID == homeID && authorizationGeneration == generation &&
            state == .unlocked(session) && session.expiresAt > now()
    }

    func beginPINEntry() {
        guard state == .locked else { return }
        errorMessage = nil
    }

    func unlock(homeID: UUID, pin: String) async {
        guard retryAfter.map({ $0 <= now() }) ?? true,
              state == .locked,
              scopedHomeID == homeID,
              HomeAdminSessionService.isValidPIN(pin) else {
            return
        }

        state = .verifying
        errorMessage = nil
        let attemptID = UUID()
        unlockAttemptID = attemptID

        do {
            let session = try await service.unlock(homeID: homeID, pin: pin)
            guard unlockAttemptID == attemptID,
                  scopedHomeID == homeID else {
                await service.lock(homeID: homeID, sessionToken: session.token)
                return
            }
            guard !Task.isCancelled, session.expiresAt > now() else {
                await service.lock(homeID: homeID, sessionToken: session.token)
                clearLocalSession(); return
            }
            unlockAttemptID = nil
            if let key = lockoutKey { lockouts.set(nil, key: key) }
            retryAfter = nil
            authorizationGeneration = UUID()
            state = .unlocked(session)
            scheduleExpiration(for: session, homeID: homeID)
        } catch {
            guard unlockAttemptID == attemptID,
                  scopedHomeID == homeID else { return }
            unlockAttemptID = nil
            state = .locked
            if case HomeAdminSessionError.locked(let until) = error, let key = lockoutKey {
                lockouts.set(until, key: key); restoreLockout()
            }
            errorMessage = error.localizedDescription
        }
    }

    func lock() {
        let revocation = revocationRequest()
        clearLocalSession()
        revokeIfNeeded(revocation)
    }

    func extendSessionAfterAdminActivity() {
        guard let scopedHomeID,
              case .unlocked(let session) = state else {
            return
        }

        // Review RPCs do not return a new deadline. Never manufacture server authorization lifetime.
        guard session.expiresAt > now() else { lock(); return }
        scheduleExpiration(for: session, homeID: scopedHomeID)
    }

    private func clearLocalSession() {
        authorizationGeneration = UUID()
        expirationTask?.cancel()
        expirationTask = nil
        unlockAttemptID = nil
        state = .locked
        errorMessage = nil
    }

    private func revocationRequest() -> (homeID: UUID, token: String)? {
        guard let scopedHomeID,
              case .unlocked(let session) = state else {
            return nil
        }
        return (scopedHomeID, session.token)
    }

    private func revokeIfNeeded(_ request: (homeID: UUID, token: String)?) {
        guard let request else { return }
        Task {
            await service.lock(homeID: request.homeID, sessionToken: request.token)
        }
    }

    private func scheduleExpiration(for session: HomeAdminSession, homeID: UUID) {
        expirationTask?.cancel()
        let delay = max(0, session.expiresAt.timeIntervalSince(now()))
        expirationTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            guard !Task.isCancelled,
                  let self,
                  self.scopedHomeID == homeID,
                  case .unlocked(let activeSession) = self.state,
                  activeSession.token == session.token else {
                return
            }
            self.lock()
        }
    }
}

enum HomeAdminSessionError: LocalizedError {
    case incorrectPIN
    case tooManyAttempts
    case locked(Date)
    case contractUnavailable
    case clientUpdateRequired
    case serviceUnavailable
    case invalidResponse
    case unlockFailed

    var errorDescription: String? {
        switch self {
        case .incorrectPIN:
            return "Incorrect PIN"
        case .locked:
            return "Too many attempts. Try again after the displayed time."
        case .contractUnavailable:
            return "Parent PIN update is not available yet."
        case .clientUpdateRequired:
            return "Update Homey to use Parent PIN."
        case .serviceUnavailable:
            return "Parent PIN is temporarily unavailable. Please try again later."
        case .tooManyAttempts:
            return "Too many attempts. Try again later."
        case .invalidResponse, .unlockFailed:
            return "Admin access could not be unlocked. Please try again."
        }
    }
}

nonisolated struct HomeAdminUnlockParameters: Encodable {
    let homeID: UUID
    let pin: String

    enum CodingKeys: String, CodingKey {
        case homeID = "requested_home_id"
        case pin = "requested_pin"
    }
}

nonisolated struct HomeAdminLockParameters: Encodable {
    let homeID: UUID
    let sessionToken: String

    enum CodingKeys: String, CodingKey {
        case homeID = "requested_home_id"
        case sessionToken = "requested_session_token"
    }
}

struct AdminAccessView: View {
    @EnvironmentObject private var homeService: HomeService
    @ObservedObject var controller: HomeAdminAccessController

    var body: some View {
        Group {
            switch controller.state {
            case .locked, .verifying:
                lockedView
            case .unlocked(let session):
                unlockedView(session)
            }
        }
        .padding(.horizontal, 34)
        .padding(.top, 34)
        .padding(.bottom, 38)
        .frame(maxWidth: 1180, maxHeight: .infinity)
        .frame(maxWidth: .infinity, alignment: .center)
        .onDisappear { controller.lock() }
    }

    private var lockedView: some View {
        HomeAdminPINEntryView(homeID: homeService.selectedHomeID, controller: controller)
    }

    private func unlockedView(_ session: HomeAdminSession) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Admin")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(HomeyTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    Text("Signed in as \(session.displayName)")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(HomeyTheme.textSecondary)

                    Text(session.role.displayName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(HomeyTheme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(HomeyTheme.primarySoft, in: Capsule())
                }

                Spacer()

                Button {
                    controller.lock()
                } label: {
                    Label("Lock", systemImage: "lock.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .frame(minHeight: 52)
                        .background(HomeyTheme.primary, in: RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 78)

            if let homeID = homeService.selectedHomeID {
                AdminApprovalsView(
                    homeID: homeID,
                    session: session,
                    controller: controller
                )
            }
        }
    }
}
