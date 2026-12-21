import AVFoundation
import SwiftUI
import UIKit

/// All capture-session configuration, metadata delivery and start/stop work is confined
/// to this serial queue. The preview layer only attaches to the stable session on MainActor.
nonisolated private final class FamilyHubQRCapture: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.homey.ipad.family-hub.qr")
    private var active = false, configured = false
    private var callback: (@MainActor @Sendable (String?) -> Void)?
    func start(ready: @escaping @MainActor @Sendable () -> Void,
               callback: @escaping @MainActor @Sendable (String?) -> Void) {
        queue.async { [self] in
            self.callback = callback; active = true
            do {
                if !configured {
                    session.beginConfiguration()
                    do {
                        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { throw FamilyHubQRError.invalid }
                        let input = try AVCaptureDeviceInput(device: camera)
                        let output = AVCaptureMetadataOutput()
                        guard session.canAddInput(input), session.canAddOutput(output) else { throw FamilyHubQRError.invalid }
                        session.addInput(input); session.addOutput(output)
                        guard output.availableMetadataObjectTypes.contains(.qr) else { throw FamilyHubQRError.invalid }
                        output.setMetadataObjectsDelegate(self, queue: queue)
                        output.metadataObjectTypes = [.qr]
                        configured = true
                        session.commitConfiguration()
                    } catch { session.commitConfiguration(); throw error }
                }
                guard active else { return }
                session.startRunning()
                if !session.isRunning { finish(nil) }
                else { Task { @MainActor in ready() } }
            } catch { finish(nil) }
        }
    }
    func stop() {
        queue.async { [self] in active = false; callback = nil; if session.isRunning { session.stopRunning() } }
    }
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard active, let code = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first(where: { $0.type == .qr }),
              let value = code.stringValue else { return }
        // Stop capture before forwarding even an invalid candidate. Scan Again explicitly starts a new capture.
        finish(value)
    }
    private func finish(_ value: String?) {
        guard active else { return }
        active = false
        if session.isRunning { session.stopRunning() }
        let completion = callback; callback = nil
        Task { @MainActor in completion?(value) }
    }
}

@MainActor private final class FamilyHubQRPreview: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

@MainActor final class FamilyHubQRScannerController: UIViewController {
    var onCandidate: ((String) -> Void)?
    var onIssue: ((String) -> Void)?
    private let capture = FamilyHubQRCapture()
    private let policy = FamilyHubQRScanPolicy()
    private var visible = false
    private var permissionTask: Task<Void, Never>?
    private var backgroundObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var captureInterruptedObserver: NSObjectProtocol?
    private let preview = FamilyHubQRPreview()
    override func loadView() { view = preview; preview.backgroundColor = .black }
    override func viewDidLoad() {
        super.viewDidLoad()
        preview.previewLayer.session = capture.session
        preview.previewLayer.videoGravity = .resizeAspectFill
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.stop() }
        }
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: capture.session, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.stop(); self?.onIssue?("The camera is unavailable. Try scanning again.") }
        }
        captureInterruptedObserver = NotificationCenter.default.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: capture.session, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.stop(); self?.onIssue?("The camera was interrupted. Try scanning again.") }
        }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated); visible = true
        policy.requestPermission()
        permissionTask = Task { [weak self] in
            let allowed: Bool
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: allowed = true
            case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
            default: allowed = false
            }
            guard !Task.isCancelled, let self, visible else { return }
            policy.permission(allowed: allowed)
            guard allowed else { onIssue?("Camera access is unavailable. Allow Camera in Settings to scan the setup QR."); return }
            capture.start(ready: { [weak self] in
                guard let self, visible else { return }
                // The preview connection may not exist during the first layout before permission/configuration.
                view.setNeedsLayout()
            }) { [weak self] value in
                guard let self, visible, policy.candidate() else { return }
                if let value { onCandidate?(value) }
                else { onIssue?("The camera is unavailable. Try scanning again.") }
            }
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let orientation = view.window?.windowScene?.effectiveGeometry.interfaceOrientation,
           let connection = preview.previewLayer.connection {
            let angle: CGFloat
            switch orientation {
            case .portrait: angle = 90
            case .portraitUpsideDown: angle = 270
            case .landscapeLeft: angle = 0
            case .landscapeRight: angle = 180
            default: angle = 90
            }
            if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        }
    }
    func stop() { visible = false; policy.stop(); permissionTask?.cancel(); permissionTask = nil; capture.stop() }
    override func viewWillDisappear(_ animated: Bool) { stop(); super.viewWillDisappear(animated) }
    deinit {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        if let captureInterruptedObserver { NotificationCenter.default.removeObserver(captureInterruptedObserver) }
        capture.stop()
    }
}

struct FamilyHubQRScanner: UIViewControllerRepresentable {
    let onCandidate: (String) -> Void
    let onIssue: (String) -> Void
    func makeUIViewController(context: Context) -> FamilyHubQRScannerController {
        let controller = FamilyHubQRScannerController(); controller.onCandidate = onCandidate; controller.onIssue = onIssue
        return controller
    }
    func updateUIViewController(_ controller: FamilyHubQRScannerController, context: Context) {}
    static func dismantleUIViewController(_ controller: FamilyHubQRScannerController, coordinator: ()) {
        controller.stop(); controller.onCandidate = nil; controller.onIssue = nil
    }
}
