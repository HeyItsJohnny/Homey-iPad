import Foundation

@MainActor final class QRMockAuth: FamilyHubQRAuthenticating {
    var calls = 0
    func redeemFamilyHubQR(_ credential: FamilyHubQRCredential) async throws -> HouseholdHubPrincipal { calls += 1; throw FamilyHubQRError.unavailable }
}
@MainActor final class QRMockSessionPort: FamilyHubQRSessionPort {
    var current: FamilyHubQRSession?
    var calls = 0, clears = 0, verifications = 0
    var verifyBody: () async throws -> Void = {}
    var userBody: () async throws -> UUID = { UUID() }
    func verify(tokenHash: String) async throws { calls += 1; try await verifyBody() }
    func verifiedUserID(accessToken: String) async throws -> UUID { verifications += 1; return try await userBody() }
    func clearSession() async { clears += 1; current = nil }
}
@main struct FamilyHubQRChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(),label);count += 1 }
        let now = ISO8601DateFormatter().date(from:"2026-12-12T18:00:00Z")!
        let home = UUID(), device = UUID(), sid = UUID()
        let secret = String(repeating:"a",count:64)
        func stamp(_ date: Date) -> String {
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime,.withFractionalSeconds];return f.string(from:date)
        }
        func object() -> [String:Any] {
            ["contract_version":1,"project":"czddjigvnliclcjyxqoc","home_id":home.uuidString.lowercased(),"device_user_id":device.uuidString.lowercased(),"type":"email","token_hash":secret,"issued_at":stamp(now),"auth_expires_at":stamp(now.addingTimeInterval(3600))]
        }
        func text(_ object: [String:Any]) -> String { String(data:try! JSONSerialization.data(withJSONObject:object,options:[.sortedKeys]),encoding:.utf8)! }
        func decode(_ string:String, at:Date? = nil) throws -> FamilyHubQRCredential { try .decode(string,now:at ?? now) }
        let valid = text(object())
        #if PHONE_QR_CONTRACTS
        let phoneCredential = try JSONDecoder().decode(HouseholdDeviceSigninCredential.self, from: Data(valid.utf8))
        let phoneQR = try phoneCredential.foregroundHandoffData(home:home,device:device,now:now)
        let ipadCredential = try decode(String(data:phoneQR,encoding:.utf8)!)
        check(ipadCredential.homeID == home && ipadCredential.deviceUserID == device && ipadCredential.issuedAt == now,"actual current iPhone QR serialization accepted by iPad")
        ipadCredential.clear()
        #endif
        let credential = try decode(valid)
        check(credential.homeID == home && credential.deviceUserID == device,"exact QR targets")
        check(credential.issuedAt == now && credential.authExpiresAt == now.addingTimeInterval(3600),"exact UTC millisecond dates")
        check(!String(describing:credential).contains(secret) && !String(reflecting:credential).contains(secret) && Mirror(reflecting:credential).children.isEmpty,"no reflection disclosure")
        let hash = try credential.consume(now:now)
        check(hash == secret,"one exact token consumption")
        do { _ = try credential.consume(now:now);preconditionFailure("second consumption") } catch { count += 1 }
        for value in ["HOMEY SAMPLE ONLY - NOT A SIGN-IN CREDENTIAL","https://homey.example/scan?token="+secret,"homey://signin", "salt and pepper", "[]", "{}", "null", valid+"junk", String(repeating:"x",count:8193)] {
            do { _ = try decode(value);preconditionFailure("invalid content") } catch { count += 1 }
        }
        let replacements: [(String,Any)] = [("contract_version",2),("contract_version","1"),("contract_version",true),("project","wrong"),("type","magiclink"),("home_id","invalid"),("home_id",home.uuidString.replacingOccurrences(of:"-",with:"")),("device_user_id",""),("token_hash",String(repeating:"x",count:31)),("token_hash",String(repeating:"x",count:2049)),("token_hash",String(repeating:"x",count:40)+" "),("token_hash",String(repeating:"x",count:40)+"\u{0}"),("issued_at","2026-12-12T18:00:00Z"),("issued_at","2026-12-12T18:00:00.000+00:00"),("issued_at","2026-02-31T18:00:00.000Z"),("auth_expires_at","invalid"),("issued_at",stamp(now.addingTimeInterval(11))),("auth_expires_at",stamp(now.addingTimeInterval(86401))),("auth_expires_at",stamp(now))]
        for (key,value) in replacements {
            var bad=object();bad[key]=value
            do { _=try decode(text(bad));preconditionFailure("invalid field: \(key)") } catch { count += 1 }
        }
        for key in object().keys {
            var missing=object();missing.removeValue(forKey:key)
            do { _=try decode(text(missing));preconditionFailure("missing field") } catch { count += 1 }
        }
        var extra=object();extra["authorization_code"]="not-the-QR-credential"
        do { _=try decode(text(extra));preconditionFailure("extra field") } catch { count += 1 }
        for malformed in [valid.replacingOccurrences(of:"{",with:"{\"project\":\"czddjigvnliclcjyxqoc\","),String(valid.dropLast())+",}",valid.replacingOccurrences(of:"\"contract_version\":1",with:"\"contract_version\":1.0")] {
            do { _=try decode(malformed);preconditionFailure("strict JSON") } catch { count += 1 }
        }
        _=try decode(valid,at:now.addingTimeInterval(59.999));count += 1
        for date in [now.addingTimeInterval(60),now.addingTimeInterval(3600),now.addingTimeInterval(-11)] {
            do { _=try decode(valid,at:date);preconditionFailure("time window") } catch { count += 1 }
        }
        _=try decode(valid,at:now.addingTimeInterval(-10));count += 1
        let explicitClear=try decode(valid);explicitClear.clear()
        do { _=try explicitClear.consume(now:now);preconditionFailure("clear") } catch { count += 1 }
        let scanner=FamilyHubQRScanPolicy()
        scanner.requestPermission();scanner.permission(allowed:true)
        check(scanner.state == .scanning,"authorized camera scan")
        check(scanner.candidate() && scanner.state == .captured,"first QR captured")
        check(!scanner.candidate(),"duplicate frame suppressed")
        scanner.stop();check(!scanner.candidate() && scanner.state == .stopped,"stop cancels scan")
        scanner.requestPermission();scanner.stop();scanner.permission(allowed:true)
        check(scanner.state == .stopped,"late permission cannot start camera")
        scanner.requestPermission();scanner.permission(allowed:false)
        check(scanner.state == .denied && !scanner.candidate(),"permission denied")
        scanner.requestPermission();scanner.permission(allowed:true,available:false)
        check(scanner.state == .unavailable,"no camera state")
        #if DISABLED_GATES
        let mockAuth=QRMockAuth()
        let preview=FamilyHubQRSetupModel(auth:mockAuth,now:{now})
        preview.captured(valid)
        if case .error = preview.stage { count += 1 } else { preconditionFailure("disabled setup cannot report simulated validation success") }
        check(mockAuth.calls == 0,"disabled real setup never reaches Auth")
        preview.scanAgain();preview.captured("HOMEY SAMPLE ONLY - NOT A SIGN-IN CREDENTIAL")
        if case .error = preview.stage { count += 1 } else { preconditionFailure("sample denied") }
        check(mockAuth.calls == 0,"sample never Auth")
        preview.invalidate();check(preview.stage == .ready,"background/cancel clears state")
        let live=FamilyHubQRSetupModel(auth:mockAuth,now:{now})
        live.captured(valid)
        if case .error = live.stage { count += 1 } else { preconditionFailure("gated live") }
        check(mockAuth.calls == 0 && !FamilyHubQRActivation.signInEnabled && !FamilyHubQRActivation.liveEnabled,"both builds disabled")
        do { _=try await SupabaseFamilyHubQRAuth().redeem(try decode(valid));preconditionFailure("SDK gate") }
        catch FamilyHubQRError.unavailable { count += 1 }
        check(SDKProbe.accesses == 0,"gate before SDK/client/session/verify")
        #else
        let mockAuth = QRMockAuth()
        let model = FamilyHubQRSetupModel(auth: mockAuth, now: { now })
        model.captured(valid)
        check(model.stage == .redeeming, "active setup reaches real redemption stage")
        for _ in 0..<100 { await Task.yield() }
        check(mockAuth.calls == 1, "active setup redeems once through injected Auth")
        if case .error = model.stage { count += 1 } else { preconditionFailure("inert Auth failure shown") }
        model.scanAgain(); model.captured("HOMEY SAMPLE ONLY - NOT A SIGN-IN CREDENTIAL")
        if case .error = model.stage { count += 1 } else { preconditionFailure("sample denied") }
        check(mockAuth.calls == 1, "sample never reaches Auth")
        model.invalidate(); check(model.stage == .ready, "background/cancel clears state")
        check(FamilyHubQRActivation.signInEnabled && FamilyHubQRActivation.liveEnabled, "reviewed active in both modes")
        let adapterNow = Date()
        var adapterObject = object()
        adapterObject["issued_at"] = stamp(adapterNow)
        adapterObject["auth_expires_at"] = stamp(adapterNow.addingTimeInterval(3600))
        let adapterCredential = try decode(text(adapterObject), at: adapterNow)
        do { _ = try await SupabaseFamilyHubQRAuth().redeem(adapterCredential); preconditionFailure("inert SDK accepted") }
        catch FamilyHubQRError.uncertain { count += 1 }
        check(SDKProbe.accesses > 0, "active adapter uses injected SDK, never real Auth")
        #endif
        func jwt(role:String="homey_household_hub",sub:UUID?=nil,session:String?=nil,project:String="czddjigvnliclcjyxqoc",expiry:Date?=nil) -> String {
            let data=try! JSONSerialization.data(withJSONObject:["sub":(sub ?? device).uuidString,"session_id":session ?? sid.uuidString,"role":role,"exp":(expiry ?? now.addingTimeInterval(3600)).timeIntervalSince1970,"iss":"https://\(project).supabase.co/auth/v1"])
            return "fixture."+data.base64EncodedString().replacingOccurrences(of:"=",with:"").replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_")+".unsigned-fixture"
        }
        let port=QRMockSessionPort()
        port.verifyBody={ port.current = .init(userID:device,accessToken:jwt(),isExpired:false) }
        port.userBody={device}
        var operation: FamilyHubQRRedemption { FamilyHubQRRedemption(port:port,now:{now}) }
        let result=try await operation.run(try decode(valid))
        check(result.userID == device && result.sessionID == sid,"restricted current verified session")
        check(port.calls == 1 && port.verifications == 1,"one OTP and authoritative user verification")
        do { _=try await operation.run(try decode(valid));preconditionFailure("personal session reuse") }
        catch FamilyHubQRError.personalSession { count += 1 }
        check(port.calls == 1,"existing account never overwritten")
        let badSessions: [FamilyHubQRSession] = [
            .init(userID:device,accessToken:jwt(role:"authenticated"),isExpired:false),
            .init(userID:device,accessToken:jwt(role:"service_role"),isExpired:false),
            .init(userID:UUID(),accessToken:jwt(),isExpired:false),
            .init(userID:device,accessToken:jwt(project:"wrong"),isExpired:false),
            .init(userID:device,accessToken:jwt(sub:UUID()),isExpired:false),
            .init(userID:device,accessToken:jwt(session:""),isExpired:false),
            .init(userID:device,accessToken:jwt(session:"invalid"),isExpired:false),
            .init(userID:device,accessToken:jwt(expiry:now),isExpired:false),
            .init(userID:device,accessToken:jwt(),isExpired:true)]
        for bad in badSessions {
            port.current=nil;port.verifyBody={port.current=bad}
            let before=port.clears
            do { _=try await operation.run(try decode(valid));preconditionFailure("identity mismatch") } catch { count += 1 }
            check(port.current == nil && port.clears == before+1,"bad Auth result cleared/no unrestricted fallback")
        }
        port.current=nil;port.verifyBody={port.current = .init(userID:device,accessToken:jwt(),isExpired:false);throw FamilyHubQRError.uncertain}
        let beforeLost=port.calls
        _=try await operation.run(try decode(valid))
        check(port.calls == beforeLost+1,"lost response reconciles current session without reverify")
        port.current=nil;port.verifyBody={throw FamilyHubQRError.uncertain}
        let uncertainCredential=try decode(valid)
        let beforeUncertain=port.calls
        do { _=try await operation.run(uncertainCredential);preconditionFailure("unknown session") } catch { count += 1 }
        do { _=try await operation.run(uncertainCredential);preconditionFailure("replay") } catch { count += 1 }
        check(port.calls == beforeUncertain+1,"unknown outcome cannot replay consumed credential")
        port.current=nil;port.verifyBody={port.current = .init(userID:device,accessToken:jwt(),isExpired:false)}
        port.userBody={ port.current = .init(userID:device,accessToken:jwt(session:UUID().uuidString),isExpired:false);return device }
        do { _=try await operation.run(try decode(valid));preconditionFailure("session switch") } catch { count += 1 }
        check(port.current == nil,"session change during verification fails closed")
        port.current=nil;port.userBody={port.current = .init(userID:device,accessToken:jwt(role:"authenticated"),isExpired:false);return device}
        do { _=try await operation.run(try decode(valid));preconditionFailure("role changed during verification") } catch { count += 1 }
        check(port.current == nil,"same-session role change denied")
        var delayed:CheckedContinuation<Void,Error>?
        port.current=nil;port.userBody={device};port.verifyBody={try await withCheckedThrowingContinuation {delayed=$0}}
        let cancelledCredential=try decode(valid)
        let pending=Task { try? await operation.run(cancelledCredential) }
        while delayed == nil {await Task.yield()}
        pending.cancel();port.current = .init(userID:device,accessToken:jwt(),isExpired:false);delayed!.resume()
        _=await pending.value
        check(port.current == nil,"late sign-in after cancellation cleared")
        port.current=nil;port.verifyBody={throw FamilyHubQRError.uncertain}
        let ledger=FamilyHubQROneUseLedger()
        let once=FamilyHubQRRedemption(port:port,now:{now},ledger:ledger)
        let beforeReplay=port.calls
        do { _=try await once.run(try decode(valid));preconditionFailure("uncertain first attempt") } catch { count += 1 }
        do { _=try await once.run(try decode(valid));preconditionFailure("rescanned consumed credential") } catch { count += 1 }
        check(port.calls == beforeReplay+1,"rescan of same one-use credential cannot replay Auth")
        #if DISABLED_GATES
        check(FamilyHubQROneAttemptNetwork.sharedClientSession() === URLSession.shared,"gates OFF preserve exact existing network session")
        #else
        let networkSession = FamilyHubQROneAttemptNetwork.sharedClientSession()
        check(networkSession !== URLSession.shared && networkSession.configuration.protocolClasses?.first.map { String(describing: $0) } == "FamilyHubQROneAttemptProtocol", "active shared client installs the narrow one-attempt QR protocol")
        networkSession.invalidateAndCancel()
        #endif
        var request=URLRequest(url:URL(string:"https://czddjigvnliclcjyxqoc.supabase.co/auth/v1/verify")!)
        request.httpMethod="POST";request.httpBody=try JSONSerialization.data(withJSONObject:["type":"email","token_hash":secret])
        let networkGate=FamilyHubQRHTTPAttemptGate()
        check(!FamilyHubQROneAttemptNetwork.matches(request,gate:networkGate),"normal Auth unaffected outside exclusive QR operation")
        let lease=try networkGate.begin()
        check(FamilyHubQROneAttemptNetwork.matches(request,gate:networkGate),"narrow exclusive SDK QR verify transport match")
        check(networkGate.claim(lease) && !networkGate.claim(lease),"SDK-level retries cannot forward second physical request")
        do { _=try networkGate.begin();preconditionFailure("concurrent QR network operation") } catch { count += 1 }
        networkGate.end(UUID());check(networkGate.current == lease,"stale cleanup cannot clear current network lease")
        networkGate.end(lease)
        request.httpBody=try JSONSerialization.data(withJSONObject:["type":"email","token":"123456"])
        check(!FamilyHubQROneAttemptNetwork.matches(request,gate:networkGate),"ordinary email OTP transport untouched")
        let nextLease=try networkGate.begin()
        check(!networkGate.claim(lease),"old network lease cannot consume a new request")
        request.url=URL(string:"https://other.example/auth/v1/verify")
        check(!FamilyHubQROneAttemptNetwork.matches(request,gate:networkGate),"foreign host never routed")
        request.url=URL(string:"https://czddjigvnliclcjyxqoc.supabase.co/auth/v1/verify");request.httpMethod="GET"
        check(!FamilyHubQROneAttemptNetwork.matches(request,gate:networkGate),"GET never receives QR transport behavior")
        networkGate.end(nextLease)
        check((FamilyHubQROneAttemptNetwork.uncertainError() as Error) as? URLError == nil,"SDK retry interceptor cannot retry uncertain QR error")
        print("Family Hub QR: \(count) deterministic assertions passed")
    }
}
