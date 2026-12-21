import Auth
import SwiftUI

@MainActor struct FamilyHubQRSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var homes: HomeService
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var authentication: AuthenticationService
    @StateObject private var model: FamilyHubQRSetupModel
    @State private var scanning = false
    @State private var cameraIssue: String?
    @State private var scannerID = UUID()
    init(authentication: AuthenticationService) {
        self.authentication = authentication
        _model = StateObject(wrappedValue: FamilyHubQRSetupModel(auth: authentication))
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if scanning && scenePhase == .active && model.stage == .ready {
                FamilyHubQRScanner(onCandidate: { value in scanning = false; model.captured(value) },
                                   onIssue: { issue in scanning = false; cameraIssue = issue })
                    .id(scannerID).ignoresSafeArea()
                RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.85), lineWidth: 3)
                    .frame(maxWidth: 360, maxHeight: 360).aspectRatio(1, contentMode: .fit)
                    .padding(48).frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
            }
            if scanning {
                VStack(spacing: 12) {
                    Spacer()
                    Text("Scan the setup QR on the parent's iPhone.").font(.headline)
                }
                .foregroundStyle(.white).padding(.top, 80).padding(.bottom, 40).padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 20) {
                        Text("Set Up as Family Hub").font(.largeTitle.bold())
                        Text("Scan the setup QR on the parent's iPhone.").font(.body)
                        if authentication.session != nil && model.stage != .redeeming && model.stage != .signedIn {
                            Text("Sign out of the current account before setting up a Family Hub.")
                        } else if let issue = cameraIssue {
                            Text(issue)
                            scanButton
                        } else {
                            switch model.stage {
                            case .ready: scanButton
                            case .redeeming: ProgressView("Verifying device sign-in…").tint(.white)
                            case .signedIn:
                                Text("Next, authorize this device separately from Household Devices on iPhone.")
                            case .error(let message):
                                Text(message)
                                scanButton
                            }
                        }
                    }
                    .foregroundStyle(.white).multilineTextAlignment(.center).padding(32).padding(.top, 90)
                    .frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
            }
            Button("Cancel") { stop(); dismiss() }
                .font(.headline).foregroundStyle(.white).padding(12)
                .background(.black.opacity(0.45), in: Capsule()).padding(20)
                .accessibilityHint("Stops the camera and clears temporary setup data")
        }
        .privacySensitive()
        .onChange(of: scenePhase) { _, phase in if phase != .active { stop() } }
        .onChange(of: homes.recipeSaveGeneration) { _, _ in stop() }
        .onChange(of: authentication.recipeSaveGeneration) { _, _ in if model.stage != .redeeming { stop() } }
        .onChange(of: authentication.session?.user.id) { _, _ in if model.stage != .redeeming { stop() } }
        .onDisappear { stop() }
    }
    private var scanButton: some View {
        Button(cameraIssue == nil && model.stage == .ready ? "Scan QR Code" : "Scan Again") {
            guard authentication.session == nil else { return }
            model.scanAgain(); cameraIssue = nil; scannerID = UUID(); scanning = true
        }
        .buttonStyle(.borderedProminent).tint(HomeyTheme.primary).frame(minHeight: 44)
    }
    private func stop() { scanning = false; cameraIssue = nil; model.invalidate() }
}
