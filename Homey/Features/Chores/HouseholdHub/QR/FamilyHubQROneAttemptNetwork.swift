import Foundation

/// Supabase 2.53 Auth retries POST on selected failures. Only QR token-hash verification
/// gets a one-attempt transport; ordinary Auth/PKCE and all current gated-off traffic stay unchanged.
nonisolated enum FamilyHubQROneAttemptNetwork {
    static func sharedClientSession() -> URLSession {
        guard FamilyHubQRActivation.liveEnabled else { return .shared }
        let config = URLSessionConfiguration.default
        config.protocolClasses = [FamilyHubQROneAttemptProtocol.self] + (config.protocolClasses ?? [])
        return URLSession(configuration: config)
    }
    static func matches(_ request: URLRequest, gate: FamilyHubQRHTTPAttemptGate = .shared) -> Bool {
        request.httpMethod == "POST" && request.url?.scheme == "https" &&
            request.url?.host == "czddjigvnliclcjyxqoc.supabase.co" && request.url?.path == "/auth/v1/verify" &&
            request.url?.query == nil && gate.current != nil
    }
    // The SDK retries URLError timeouts/connection failures and HTTP 5xx. This deliberately
    // non-URL error exposes neither response body nor bearer and is not retryable by that interceptor.
    static func uncertainError() -> NSError { NSError(domain: "com.homey.family-hub.qr.uncertain", code: 1) }
}

nonisolated private final class FamilyHubQROneAttemptProtocol: URLProtocol, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var forwardingTask: URLSessionDataTask?
    private var forwarding: URLSession?
    private var stopped = false
    override class func canInit(with request: URLRequest) -> Bool { FamilyHubQROneAttemptNetwork.matches(request) }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        // An exclusive QR Auth operation owns this lease. Permit one physical request,
        // including when URLSession represents the JSON body as an HTTP body stream.
        guard let lease = FamilyHubQRHTTPAttemptGate.shared.current,
              FamilyHubQRHTTPAttemptGate.shared.claim(lease) else {
            client?.urlProtocol(self, didFailWithError: FamilyHubQROneAttemptNetwork.uncertainError()); return
        }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.httpCookieStorage = nil; config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 20; config.timeoutIntervalForResource = 20
        // No custom protocols in this private forwarding session, and no disk/cache/cookie persistence.
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        lock.lock()
        guard !stopped else { lock.unlock(); session.invalidateAndCancel(); return }
        forwarding = session
        let requestTask = session.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }
            lock.lock(); let cancelled = stopped; lock.unlock()
            guard !cancelled else { return }
            if error != nil || (response as? HTTPURLResponse).map({ !(200..<300).contains($0.statusCode) }) ?? true {
                client?.urlProtocol(self, didFailWithError: FamilyHubQROneAttemptNetwork.uncertainError())
            } else if let response {
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                if let data { client?.urlProtocol(self, didLoad: data) }
                client?.urlProtocolDidFinishLoading(self)
            }
            session.finishTasksAndInvalidate()
        }
        forwardingTask = requestTask; lock.unlock(); requestTask.resume()
    }
    override func stopLoading() {
        lock.lock(); stopped = true; let pending = forwardingTask; let session = forwarding
        forwardingTask = nil; forwarding = nil; lock.unlock()
        pending?.cancel(); session?.invalidateAndCancel()
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil) // Do not forward a bearer to any redirected target.
    }
}

/// Non-secret synchronization only. No credential, user, Home or request body is stored.
nonisolated final class FamilyHubQRHTTPAttemptGate: @unchecked Sendable {
    static let shared = FamilyHubQRHTTPAttemptGate()
    private let lock = NSLock()
    private var lease: UUID?
    private var sent = false
    var current: UUID? { lock.lock(); defer { lock.unlock() }; return lease }
    func begin() throws -> UUID {
        lock.lock(); defer { lock.unlock() }
        guard lease == nil else { throw FamilyHubQRError.uncertain }
        let token = UUID(); lease = token; sent = false; return token
    }
    func claim(_ token: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard lease == token, !sent else { return false }
        sent = true; return true
    }
    func end(_ token: UUID) {
        lock.lock(); defer { lock.unlock() }
        guard lease == token else { return }
        lease = nil; sent = false
    }
}
