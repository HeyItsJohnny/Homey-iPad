import AuthenticationServices
import SwiftUI
import UIKit

@MainActor final class GoogleCalendarWebSession: NSObject, GoogleCalendarConsentBrowser, ASWebAuthenticationPresentationContextProviding {
    weak var window: UIWindow?
    private var session: ASWebAuthenticationSession?
    private var continuation: CheckedContinuation<URL, Error>?
    private var revision = UUID()
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window ?? ASPresentationAnchor() }
    func authenticate(_ url: URL) async throws -> URL {
        guard session == nil, let window, !window.isHidden,
              window.windowScene?.activationState == .foregroundActive else { throw GoogleCalendarError.unavailable }
        let token = UUID(); revision = token
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                let session = ASWebAuthenticationSession(url: url, callback: .customScheme("homeyipad")) { [weak self] url, error in
                    Task { @MainActor in
                        guard let self, self.revision == token else { return }
                        if let url { self.finish(.success(url)) }
                        else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                            self.finish(.failure(GoogleCalendarError.cancelled))
                        } else { self.finish(.failure(GoogleCalendarError.unavailable)) }
                    }
                }
                session.presentationContextProvider = self
                session.prefersEphemeralWebBrowserSession = true
                self.session = session
                if !session.start() { finish(.failure(GoogleCalendarError.unavailable)) }
            }
        } onCancel: { Task { @MainActor in if self.revision == token { self.cancel() } } }
    }
    func resume(with url: URL) { finish(.success(url)) }
    func cancel() { finish(.failure(CancellationError())) }
    private func finish(_ result: Result<URL, Error>) {
        let pending = continuation, active = session
        continuation = nil; session = nil; revision = UUID()
        pending?.resume(with: result); active?.cancel()
    }
}

/// Captures this scene's window, rather than guessing a process-global key window.
struct GoogleCalendarWindowReader: UIViewRepresentable {
    let browser: GoogleCalendarWebSession
    func makeUIView(context: Context) -> WindowView {
        let view = WindowView(); view.onWindow = { [weak browser] in browser?.window = $0 }; return view
    }
    func updateUIView(_ uiView: WindowView, context: Context) { browser.window = uiView.window }
    final class WindowView: UIView {
        var onWindow: ((UIWindow?) -> Void)?
        override func didMoveToWindow() { super.didMoveToWindow(); onWindow?(window) }
    }
}
