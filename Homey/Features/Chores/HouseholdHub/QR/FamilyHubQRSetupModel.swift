import Combine
import Foundation

nonisolated enum FamilyHubQRScanState: Equatable { case idle, requestingPermission, scanning, captured, denied, unavailable, stopped }
/// Camera event policy is independent of the hardware implementation and tested with synthetic events.
@MainActor final class FamilyHubQRScanPolicy {
    private(set) var state: FamilyHubQRScanState = .idle
    func requestPermission() { state = .requestingPermission }
    func permission(allowed: Bool, available: Bool = true) {
        guard state == .requestingPermission else { return }
        state = !allowed ? .denied : available ? .scanning : .unavailable
    }
    func candidate() -> Bool { guard state == .scanning else { return false }; state = .captured; return true }
    func stop() { state = .stopped }
}

@MainActor final class FamilyHubQRSetupModel: ObservableObject {
    enum Stage: Equatable { case ready, redeeming, signedIn, error(String) }
    @Published private(set) var stage: Stage = .ready
    private let auth: any FamilyHubQRAuthenticating
    private let now: () -> Date
    private var task: Task<Void, Never>?
    private var generation = UUID()
    init(auth: any FamilyHubQRAuthenticating, now: @escaping () -> Date = { Date() }) {
        self.auth = auth; self.now = now
    }
    func captured(_ text: String) {
        guard stage == .ready else { return }
        do {
            let credential = try FamilyHubQRCredential.decode(text, now: now())
            guard FamilyHubQRActivation.liveEnabled else { credential.clear(); throw FamilyHubQRError.unavailable }
            stage = .redeeming
            let epoch = generation
            task = Task { [weak self] in
                defer { credential.clear() }
                guard let self else { return }
                do {
                    try Task.checkCancellation()
                    _ = try await auth.redeemFamilyHubQR(credential)
                    guard !Task.isCancelled, generation == epoch else { return }
                    stage = .signedIn
                } catch {
                    guard !Task.isCancelled, generation == epoch else { return }
                    stage = .error((error as? FamilyHubQRError ?? .identity).localizedDescription)
                }
            }
        } catch { stage = .error((error as? FamilyHubQRError ?? .invalid).localizedDescription) }
    }
    func scanAgain() { invalidate(); stage = .ready }
    func invalidate() { generation = UUID(); task?.cancel(); task = nil; stage = .ready }
}
