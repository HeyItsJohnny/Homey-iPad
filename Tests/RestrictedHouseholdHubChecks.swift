import Foundation

@MainActor final class HubMemoryStore: HouseholdHubCapabilityStoring {
    var record: HouseholdHubCapability?
    var locked = false
    var clears = 0
    func restore(principal: HouseholdHubPrincipal) throws -> HouseholdHubCapability? {
        if locked { throw HouseholdHubError.storageLocked }
        guard record?.principal.sameSession(as: principal) == true else { record = nil; return nil }; return record
    }
    func save(_ capability: HouseholdHubCapability) throws { if locked { throw HouseholdHubError.storageLocked }; record = capability }
    func clear() throws { clears += 1; if locked { throw HouseholdHubError.storageLocked }; record = nil }
}
@MainActor final class HubFixtureTransport: HouseholdHubTransport {
    var calls: [HouseholdHubRequest] = []
    var handler: (HouseholdHubRequest) async throws -> Data = { _ in throw HouseholdHubError.offline }
    func send(_ request: HouseholdHubRequest, principal: HouseholdHubPrincipal) async throws -> Data {
        calls.append(request); return try await handler(request)
    }
}
@MainActor final class PINFixtureTransport: HomeAdminPINTransport {
    var calls: [HomeAdminPINContract] = []
    var locked = 0
    var handler: () async throws -> Data = { throw HouseholdHubError.offline }
    func unlock(homeID: UUID, pin: String, contract: HomeAdminPINContract) async throws -> Data {
        calls.append(contract); return try await handler()
    }
    func lock(homeID: UUID, token: String) async { locked += 1 }
}
@MainActor final class PINMemoryLockouts: HomeAdminLockoutStoring {
    var dates: [String:Date] = [:]
    func deadline(key: String) -> Date? { dates[key] }
    func set(_ deadline: Date?, key: String) { dates[key] = deadline }
}

@main struct RestrictedHouseholdHubChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ value: @autoclosure () throws -> Bool, _ label: String) { precondition(try! value(), label); count += 1 }
        func json(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) }
        let now = ISO8601DateFormatter().date(from:"2026-12-11T20:00:00Z")!, home = UUID(), user = UUID(), session = UUID(), occurrence = UUID(), childA = UUID(), childB = UUID()
        let project = "czddjigvnliclcjyxqoc"
        let expiry = now.addingTimeInterval(7*86400-10)
        func stamp(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
        func jwt(role: String = HouseholdHubPrincipal.role, sub: UUID? = nil, sid: UUID? = nil, expiration: Date? = nil, issuer: String? = nil) -> String {
            let payload = json(["sub":(sub ?? user).uuidString,"session_id":(sid ?? session).uuidString,"role":role,"exp":(expiration ?? now.addingTimeInterval(3600)).timeIntervalSince1970,"iss":issuer ?? "https://\(project).supabase.co/auth/v1"])
            return "fixture." + payload.base64EncodedString().replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_") + ".unsigned-fixture"
        }
        let principal = try HouseholdHubPrincipal.parse(accessToken: jwt(), userID: user, project: project, now: now)
        check(principal.userID == user && principal.sessionID == session, "restricted issued-session context")
        check(HouseholdHubPrincipal.sessionIdentifier(in: jwt()) == session, "parent scope uses session identity")
        for token in [jwt(role:"authenticated"), jwt(role:"service_role"), jwt(sub:UUID()), jwt(issuer:"https://wrong.supabase.co/auth/v1"), "bad.token"] {
            do { _ = try HouseholdHubPrincipal.parse(accessToken: token, userID: user, project: project, now: now); preconditionFailure("principal denied") }
            catch { count += 1 }
        }
        do { _ = try HouseholdHubPrincipal.parse(accessToken: jwt(expiration:now.addingTimeInterval(-1)), userID: user, project: project, now: now); preconditionFailure("expiry") }
        catch HouseholdHubError.expired { count += 1 }
        let credential = HouseholdHubCapability(principal: principal, homeID: home, token: .init(value:"fixture-capability"), issuedAt:now, expiresAt:expiry)
        try credential.validate(principal: principal, now: now); count += 1
        do { try credential.validate(principal: principal, now: expiry); preconditionFailure("absolute expiry") }
        catch HouseholdHubError.expired { count += 1 }
        let different = HouseholdHubPrincipal(project:project,userID:user,sessionID:UUID(),authExpiresAt:now.addingTimeInterval(3600))
        do { try credential.validate(principal:different,now:now); preconditionFailure("session-bound") }
        catch HouseholdHubError.stale { count += 1 }
        let overlong = HouseholdHubCapability(principal:principal,homeID:home,token:.init(value:"fixture"),issuedAt:now,expiresAt:now.addingTimeInterval(7*86400+1))
        do { try overlong.validate(principal:principal,now:now); preconditionFailure("no unlimited renewal") }
        catch HouseholdHubError.invalidResponse { count += 1 }
        check(!String(describing:credential).contains("fixture-capability") && !String(reflecting:credential).contains("fixture-capability"), "secret descriptions redacted")
        let requests: [HouseholdHubRequest] = [.claim(code:.init(value:"pair")),.rotate(capability:credential.token),.lock(capability:credential.token),.week(capability:credential.token,monday:"2026-12-07"),.complete(capability:credential.token,occurrence:occurrence,assignee:childA)]
        let expectedKeys: [Set<String>] = [["requested_authorization_code"],["requested_capability"],["requested_capability"],["requested_capability","requested_week_start"],["requested_capability","requested_occurrence_id","requested_assignee_user_id"]]
        #if DISABLED_GATES
        for (index, request) in requests.enumerated() {
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as! [String:Any]
            check(Set(object.keys) == expectedKeys[index], "exact reviewed RPC keys")
            check(!request.enabled, "request gates off")
            do { _ = try await SupabaseHouseholdHubTransport().send(request,principal:principal); preconditionFailure("live transport gate") }
            catch HouseholdHubError.unavailable { count += 1 }
        }
        check(SDKProbe.accesses == 0, "disabled transport never accesses session/client")
        check(!HouseholdHubActivation.authHookVerified && !HouseholdHubActivation.enrollmentEnabled && !HouseholdHubActivation.boardReadsEnabled && !HouseholdHubActivation.completionEnabled && !HouseholdHubActivation.pinV2Authoritative, "Debug and Release immutable activation off")
        #else
        for (index, request) in requests.enumerated() {
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as! [String:Any]
            check(Set(object.keys) == expectedKeys[index], "active exact reviewed RPC keys")
            check(request.enabled, "reviewed restricted request active")
            do { _ = try await SupabaseHouseholdHubTransport().send(request, principal: principal); preconditionFailure("invalid SDK identity accepted") }
            catch HouseholdHubError.restrictedSessionRequired { count += 1 }
        }
        check(SDKProbe.accesses > 0, "active transport validates inert SDK identity and denies it")
        #endif
        let keychain = HouseholdHubKeychainStore(project:project)
        try keychain.save(credential)
        check(KeychainProbe.lastAdded["accessible"] as? String == "when-unlocked-this-device-only", "device-only unlocked accessibility")
        check(KeychainProbe.lastAdded["synchronizable"] as? Bool == false, "no iCloud sync")
        check(KeychainProbe.lastAdded["access-group"] == nil, "no extension access group")
        check((KeychainProbe.lastAdded["account"] as? String)?.contains(home.uuidString) == true, "Home-scoped key")
        check((KeychainProbe.lastAdded["account"] as? String)?.contains(session.uuidString) == true, "Auth-session-scoped key")
        check((KeychainProbe.lastAdded["service"] as? String)?.contains(project) == true, "project-scoped namespace")
        let restored = try keychain.restore(principal:principal)
        check(restored == credential, "actual store serialization restores")
        check(try keychain.restore(principal:different) == nil, "actual store rejects incompatible session")
        try keychain.save(credential); KeychainProbe.status = errSecInteractionNotAllowed
        do { _ = try keychain.restore(principal:principal); preconditionFailure("locked Keychain") }
        catch HouseholdHubError.storageLocked { count += 1 }
        KeychainProbe.status = errSecSuccess; try keychain.clear()
        check(KeychainProbe.data == nil, "actual store clearing")
        let week = try WeeklyTasksWeek(containing: now,timezone:"America/Los_Angeles")
        let monday = HouseholdHubDate.string(week.start,calendar:week.calendar)
        var states: [UUID:String] = [childA:"assigned",childB:"completed"]
        var photo = false, approval = false
        func boardData(homeID:UUID? = nil, version:Int = 1) -> Data {
            json(["contract_version":version,"home_id":(homeID ?? home).uuidString,"week_start":monday,"timezone":"America/Los_Angeles","assignments":[childA,childB].map { child in
                ["occurrence_id":occurrence.uuidString,"assignee_user_id":child.uuidString,"assignee_name":child == childA ? "Sample A":"Sample B","title":"Sample task","item_type":"task","due_local_date":monday,"status":states[child]!,"points":3,"requires_approval":approval,"requires_photo":photo] as [String:Any]
            }])
        }
        func rosterData() -> Data {
            json(["contract_version": 1, "home_id": home.uuidString, "members": [childA, childB].map { id in
                ["id": id.uuidString, "display_name": id == childA ? "Sample A" : "Sample B", "avatar_base64": NSNull()] as [String: Any]
            }])
        }
        let board = try JSONDecoder().decode(HouseholdHubWeek.self,from:boardData())
        try board.validate(home:home,monday:monday)
        let scope = WeeklyTasksScope(homeID:home,userID:user,homeGeneration:UUID(),accountGeneration:UUID(),timezone:board.timezone,role:HouseholdHubPrincipal.role)
        let rows = WeeklyTasksProjection.rows(try board.snapshot(),scope:scope,week:week)
        check(rows.count == 2 && Set(rows.map(\.id)).count == 2, "occurrence/person identity")
        check(Set(rows.map(\.status)) == [.assigned,.completed], "independent child states")
        check(rows.allSatisfy { $0.occurrence.points == 3 }, "snapshot points retained")
        do { try board.validate(home:UUID(),monday:monday); preconditionFailure("wrong Home") }
        catch HouseholdHubError.wrongHome { count += 1 }
        do { let v = try JSONDecoder().decode(HouseholdHubWeek.self,from:boardData(version:2)); try v.validate(home:home,monday:monday); preconditionFailure("version") }
        catch HouseholdHubError.invalidResponse { count += 1 }
        do { try board.validate(home:home,monday:"2026-12-08"); preconditionFailure("wrong Monday") }
        catch HouseholdHubError.invalidResponse { count += 1 }
        let memory = HubMemoryStore(); memory.record = credential
        let transport = HubFixtureTransport()
        let controller = HouseholdHubController(transport:transport,store:memory,now:{now})
        let gen = UUID()
        try controller.bind(principal,generation:gen)
        check(controller.enrollment == .enrolled && controller.homeID == home, "compatible launch restoration")
        transport.handler = { request in
            switch request {
            case .familyMembers: return rosterData()
            case .week: return boardData()
            case .complete(_, let o, let child):
                states[child] = approval ? "awaiting_approval":"completed"
                return json([["contract_version":1,"occurrence_id":o.uuidString,"assignee_user_id":child.uuidString,"assignment_status":states[child]!,"approval_required":approval]])
            default: throw HouseholdHubError.offline
            }
        }
        try await controller.bootstrap()
        _ = try await controller.load(scope:scope,week:week)
        await controller.complete(rows[0].member.id == childA ? rows[0].id:rows[1].id)
        check(controller.board?.assignments.first { $0.assignee_user_id == childA }?.status == .completed, "approval-off authoritative completion")
        check(controller.board?.assignments.first { $0.assignee_user_id == childB }?.status == .completed, "other child's independent state")
        check(controller.board?.assignments.first?.points == 3, "no local points award")
        check(transport.calls.filter { $0.name == "complete_household_hub_assignment" }.count == 1, "no PIN and one mutation")
        states[childA] = "assigned"; approval = true
        _ = try await controller.load(scope:scope,week:week)
        await controller.complete(.init(occurrenceID:occurrence,userID:childA))
        check(controller.board?.assignments.first { $0.assignee_user_id == childA }?.status == .awaitingApproval, "approval-on authoritative pending")
        photo = true; states[childA] = "assigned"
        _ = try await controller.load(scope:scope,week:week)
        let beforePhoto = transport.calls.count
        await controller.complete(.init(occurrenceID:occurrence,userID:childA))
        check(transport.calls.count == beforePhoto && controller.message == HouseholdHubError.photoUnavailable.localizedDescription, "photo fails before request")
        photo = false; approval = false
        _ = try await controller.load(scope:scope,week:week)
        var continuation: CheckedContinuation<Data,Error>?
        transport.handler = { request in
            if case .complete = request { return try await withCheckedThrowingContinuation { continuation = $0 } }
            if case .familyMembers = request { return rosterData() }
            return boardData()
        }
        let identity = WeeklyTaskRow.ID(occurrenceID:occurrence,userID:childA)
        let firstTap = Task { await controller.complete(identity) }
        while continuation == nil { await Task.yield() }
        let beforeDuplicate = transport.calls.count
        await controller.complete(identity)
        check(transport.calls.count == beforeDuplicate && controller.processing.contains(identity), "duplicate taps suppressed")
        states[childA] = "completed"
        continuation!.resume(returning:json([["contract_version":1,"occurrence_id":occurrence.uuidString,"assignee_user_id":childA.uuidString,"assignment_status":"completed","approval_required":false]])); await firstTap.value
        check(controller.processing.isEmpty, "processing clears after authoritative reload")
        states[childA] = "assigned"; _ = try await controller.load(scope:scope,week:week)
        var mutations = 0
        transport.handler = { request in
            if case .complete = request { mutations += 1; states[childA] = "completed"; throw HouseholdHubError.uncertain }
            return boardData()
        }
        await controller.complete(identity)
        check(mutations == 1 && controller.board?.assignments.first { $0.assignee_user_id == childA }?.status == .completed, "lost response reconciles via board")
        await controller.complete(identity); check(mutations == 1, "no blind mutation replay")
        transport.handler = { _ in throw HouseholdHubError.offline }
        do { _ = try await controller.load(scope:scope,week:week); preconditionFailure("offline") } catch { count += 1 }
        check(controller.board == nil && controller.enrollment == .enrolled, "offline clears board without samples or privilege fallback")
        transport.handler = { _ in throw HouseholdHubError.denied }
        do { _ = try await controller.load(scope:scope,week:week); preconditionFailure("revoked") } catch { count += 1 }
        check(controller.homeID == nil && memory.record == nil, "revoked capability clears state/storage")
        memory.record = credential; try controller.bind(principal,generation:gen)
        controller.background(); check(controller.board == nil && controller.homeID == nil, "background clears usable state")
        try controller.bind(principal,generation:gen); check(controller.enrollment == .enrolled, "foreground compatible restoration")
        try controller.bind(different,generation:UUID()); check(memory.record == nil && controller.homeID == nil, "account/session change clears capability")
        memory.record = credential
        let wrongHome = HouseholdHubController(transport:transport,store:memory,now:{now})
        do { try wrongHome.bind(principal,generation:UUID(),expectedHome:UUID()); preconditionFailure("Home switch") } catch { count += 1 }
        check(memory.record == nil, "wrong Home cannot restore")
        let enrollmentStore = HubMemoryStore(), enrollmentTransport = HubFixtureTransport()
        let enrollment = HouseholdHubController(transport:enrollmentTransport,store:enrollmentStore,now:{now})
        try enrollment.bind(principal,generation:gen)
        enrollmentTransport.handler = { _ in json([["capability_token":"fixture-paired","expires_at":stamp(expiry),"home_id":home.uuidString]]) }
        await enrollment.claim(code:"fixture-recipient-bound-code")
        check(enrollment.enrollment == .enrolled && enrollmentStore.record?.homeID == home, "claim exact response and storage")
        let wrongClaimStore = HubMemoryStore()
        let wrongClaim = HouseholdHubController(transport:enrollmentTransport,store:wrongClaimStore,now:{now})
        try wrongClaim.bind(principal,generation:gen)
        await wrongClaim.claim(code:"fixture-separate-authorization",expectedHome:UUID())
        check(wrongClaimStore.record == nil && wrongClaim.enrollment == .reauthorizationRequired, "QR Home mismatch rejected before capability storage")
        let originalDeadline = enrollmentStore.record!.expiresAt
        enrollmentTransport.handler = { _ in json([["capability_token":"fixture-rotated","expires_at":stamp(expiry)]]) }
        await enrollment.rotate()
        check(enrollmentStore.record?.token.value == "fixture-rotated" && enrollmentStore.record?.expiresAt == originalDeadline, "rotation preserves absolute expiry")
        enrollmentTransport.handler = { _ in throw HouseholdHubError.uncertain }
        await enrollment.rotate()
        check(enrollment.enrollment == .reauthorizationRequired && enrollmentStore.record == nil, "lost rotation requires parent reauthorization")
        check(enrollmentTransport.calls.filter { $0.name == "rotate_household_hub_capability" }.count == 2, "no automatic rotation replay")
        try enrollment.bind(principal,generation:gen)
        await enrollment.claim(code:"fixture-new-code")
        check(enrollment.enrollment == .reauthorizationRequired && enrollmentStore.record == nil, "lost claim is not guessed successful")
        let pin = PINFixtureTransport(), lockouts = PINMemoryLockouts()
        let pinService = HomeAdminSessionService(transport:pin,contract:.v2,now:{now})
        let admin = UUID(), pinExpiry = now.addingTimeInterval(120)
        func successPIN() -> Data { json([["outcome":"ok","retry_after":NSNull(),"session_token":"fixture-parent-token","admin_user_id":admin.uuidString,"admin_role":"owner","admin_display_name":"Sample Parent","expires_at":stamp(pinExpiry)]]) }
        pin.handler = { successPIN() }
        let parent = try await pinService.unlock(homeID:home,pin:"1234")
        check(parent.adminUserID == admin && parent.expiresAt == (try! HouseholdHubDate.timestamp(stamp(pinExpiry))), "PIN V2 nullable success decoding")
        pin.handler = { json([["outcome":"incorrect_pin","retry_after":NSNull(),"session_token":NSNull(),"admin_user_id":NSNull(),"admin_role":NSNull(),"admin_display_name":NSNull(),"expires_at":NSNull()]]) }
        do { _ = try await pinService.unlock(homeID:home,pin:"1234"); preconditionFailure("incorrect PIN") }
        catch HomeAdminSessionError.incorrectPIN { count += 1 }
        let retry = now.addingTimeInterval(900)
        pin.handler = { json([["outcome":"locked","retry_after":stamp(retry)]]) }
        do { _ = try await pinService.unlock(homeID:home,pin:"1234"); preconditionFailure("lockout") }
        catch HomeAdminSessionError.locked(let until) { check(until == (try HouseholdHubDate.timestamp(stamp(retry))), "durable server deadline") }
        let adminController = HomeAdminAccessController(service:pinService,lockouts:lockouts,now:{now})
        adminController.scope(to:home); adminController.scopeRequester("fixture-account.session")
        await adminController.unlock(homeID:home,pin:"1234")
        let pinCalls = pin.calls.count
        await adminController.unlock(homeID:home,pin:"1234")
        check(pin.calls.count == pinCalls && adminController.retryAfter != nil, "locked PIN never auto retries")
        let restoredPIN = HomeAdminAccessController(service:pinService,lockouts:lockouts,now:{now})
        restoredPIN.scope(to:home); restoredPIN.scopeRequester("fixture-account.session")
        check(restoredPIN.retryAfter == adminController.retryAfter, "retry deadline survives controller restoration")
        check(pin.calls.allSatisfy { $0 == .v2 }, "V2 failures never call legacy")
        restoredPIN.scopeRequester("different-account.session"); check(restoredPIN.retryAfter == nil, "PIN retry scope isolated")
        pin.handler = { successPIN() }
        await restoredPIN.unlock(homeID:home,pin:"1234")
        if case .unlocked(let original) = restoredPIN.state {
            restoredPIN.extendSessionAfterAdminActivity()
            if case .unlocked(let after) = restoredPIN.state { check(after.expiresAt == original.expiresAt, "no locally invented session extension") }
            else { preconditionFailure("parent session") }
        } else { preconditionFailure("parent unlock") }
        restoredPIN.scopeRequester("new-session")
        check(restoredPIN.state == .locked, "Auth session switch clears parent token")
        var latePIN: CheckedContinuation<Data,Error>?
        pin.handler = { try await withCheckedThrowingContinuation { latePIN = $0 } }
        let delayed = Task { await restoredPIN.unlock(homeID:home,pin:"1234") }
        while latePIN == nil { await Task.yield() }
        restoredPIN.scope(to:UUID())
        latePIN!.resume(returning:successPIN()); await delayed.value
        check(restoredPIN.state == .locked && pin.locked > 0, "late parent unlock revoked after Home switch")
        // Malformed/expired success rows and nullable failure rows never authorize.
        let invalidPINRows: [[String:Any]] = [
            ["outcome":"ok"],
            ["outcome":"locked"],
            ["outcome":"incorrect_pin","session_token":"fixture-unexpected"],
            ["outcome":"unexpected"],
            ["outcome":"ok","session_token":"fixture","admin_user_id":admin.uuidString,"admin_role":"member","admin_display_name":"Sample","expires_at":stamp(pinExpiry)],
            ["outcome":"ok","session_token":"fixture","admin_user_id":admin.uuidString,"admin_role":"admin","admin_display_name":"Sample","expires_at":stamp(now.addingTimeInterval(-1))]
        ]
        for invalid in invalidPINRows {
            pin.handler = { json([invalid]) }
            do { _ = try await pinService.unlock(homeID:home,pin:"1234"); preconditionFailure("invalid PIN response") } catch { count += 1 }
        }
        for invalid in [
            ["outcome":"ok","session_token":"   ","admin_user_id":admin.uuidString,"admin_role":"admin","admin_display_name":"Sample","expires_at":stamp(pinExpiry)],
            ["outcome":"ok","session_token":"fixture","admin_user_id":admin.uuidString,"admin_role":"admin","admin_display_name":"   ","expires_at":stamp(pinExpiry)]
        ] {
            pin.handler = { json([invalid]) }
            do { _=try await pinService.unlock(homeID:home,pin:"1234");preconditionFailure("malformed PIN success") }
            catch HomeAdminSessionError.invalidResponse { count += 1 }
        }
        let legacyService = HomeAdminSessionService(transport:pin,contract:.legacy,now:{now})
        let staleContractCalls = pin.calls.count
        do { _ = try await legacyService.unlock(homeID:home,pin:"1234"); preconditionFailure("legacy contract retired") }
        catch HomeAdminSessionError.contractUnavailable { count += 1 }
        check(pin.calls.count == staleContractCalls, "legacy contract denied before any transport access")
        pin.handler = { json([["session_token":"fixture-legacy","admin_user_id":admin.uuidString,"admin_role":"admin","admin_display_name":"Sample Parent","expires_at":stamp(pinExpiry)]]) }
        do { _ = try await pinService.unlock(homeID:home,pin:"1234"); preconditionFailure("legacy result cannot unlock V2") }
        catch { count += 1 }
        check(pin.calls.last == .v2, "legacy response never triggers a legacy retry")
        let emptyPINCalls = pin.calls.count
        do { _ = try await pinService.unlock(homeID:home,pin:"12"); preconditionFailure("PIN format") } catch { count += 1 }
        check(pin.calls.count == emptyPINCalls, "invalid PIN is not submitted")
        let expiryStore = HubMemoryStore(); expiryStore.record = credential
        let expiredController = HouseholdHubController(transport:transport,store:expiryStore,now:{expiry.addingTimeInterval(1)})
        do { try expiredController.bind(principal,generation:UUID()); preconditionFailure("expired restore") } catch { count += 1 }
        check(expiryStore.record == nil, "expired restoration clears credential")
        let lockedStore = HubMemoryStore(); lockedStore.record = credential; lockedStore.locked = true
        let lockedHub = HouseholdHubController(transport:transport,store:lockedStore,now:{now})
        do { try lockedHub.bind(principal,generation:gen); preconditionFailure("locked restore") } catch { count += 1 }
        check(lockedHub.enrollment != .enrolled, "locked storage never grants local authority")
        lockedHub.forget(); lockedStore.locked = false
        try lockedHub.bind(principal,generation:gen)
        check(lockedStore.record == nil && lockedHub.enrollment != .enrolled, "failed local clearing retried after unlock")
        let delayedStore = HubMemoryStore(); delayedStore.record = credential
        let delayedTransport = HubFixtureTransport()
        let delayedHub = HouseholdHubController(transport:delayedTransport,store:delayedStore,now:{now})
        try delayedHub.bind(principal,generation:gen)
        delayedTransport.handler = { request in
            if case .familyMembers = request { return rosterData() }
            return boardData()
        }
        _ = try await delayedHub.bootstrap()
        states[childA] = "assigned"
        _ = try await delayedHub.load(scope:scope,week:week)
        var lateCompletion: CheckedContinuation<Data,Error>?
        delayedTransport.handler = { _ in try await withCheckedThrowingContinuation { lateCompletion = $0 } }
        let completing = Task { await delayedHub.complete(identity) }
        while lateCompletion == nil { await Task.yield() }
        delayedHub.background()
        lateCompletion!.resume(returning:json([["contract_version":1,"occurrence_id":occurrence.uuidString,"assignee_user_id":childA.uuidString,"assignment_status":"completed","approval_required":false]]))
        await completing.value
        check(delayedHub.board == nil && delayedHub.homeID == nil, "stale async completion cannot republish after background")
        let schemaData = json(["contract_version":1,"home_id":home.uuidString,"week_start":monday,"timezone":"America/Los_Angeles","assignments":[]])
        let emptyBoard = try JSONDecoder().decode(HouseholdHubWeek.self,from:schemaData)
        try emptyBoard.validate(home:home,monday:monday)
        check(try emptyBoard.snapshot().occurrences.isEmpty, "empty live board remains empty")
        let wrongResult = try JSONDecoder().decode(HouseholdHubCompletion.self,from:json(["contract_version":2,"occurrence_id":occurrence.uuidString,"assignee_user_id":childA.uuidString,"assignment_status":"completed","approval_required":false]))
        do { try wrongResult.validate(row:board.assignments[0]); preconditionFailure("completion version") } catch { count += 1 }
        pin.handler = { throw PostgrestError(code:"0A000",message:"Parent PIN client update required") }
        do { _ = try await pinService.unlock(homeID:home,pin:"1234"); preconditionFailure("server update requirement") }
        catch HomeAdminSessionError.clientUpdateRequired { count += 1 }
        let invalidRotationStore = HubMemoryStore(); invalidRotationStore.record = credential
        let invalidRotationTransport = HubFixtureTransport()
        let invalidRotation = HouseholdHubController(transport:invalidRotationTransport,store:invalidRotationStore,now:{now})
        try invalidRotation.bind(principal,generation:gen)
        invalidRotationTransport.handler = { _ in json([["capability_token":"fixture-replacement","expires_at":stamp(expiry.addingTimeInterval(60))]]) }
        await invalidRotation.rotate()
        check(invalidRotationStore.record == nil && invalidRotation.enrollment == .reauthorizationRequired, "rotation cannot extend expiry")
        let staleStore = HubMemoryStore(); staleStore.record = credential
        let staleTransport = HubFixtureTransport()
        let loadingHub = HouseholdHubController(transport:staleTransport,store:staleStore,now:{now})
        try loadingHub.bind(principal,generation:gen)
        var lateBoard: CheckedContinuation<Data,Error>?
        staleTransport.handler = { _ in try await withCheckedThrowingContinuation { lateBoard = $0 } }
        let oldRead = Task { try? await loadingHub.bootstrap() }
        while lateBoard == nil { await Task.yield() }
        try loadingHub.bind(different,generation:UUID())
        lateBoard!.resume(returning:boardData()); _ = await oldRead.value
        check(loadingHub.board == nil && loadingHub.homeID == nil, "stale board cannot republish after session switch")
        for code in ["42501","PGRST301","PGRST302","PGRST303"] {
            check(HomeAdminAuthorizationFailure.requiresRelock(PostgrestError(code:code,message:"Membership no longer valid")), "authorization denial clears parent state")
        }
        check(HomeAdminAuthorizationFailure.requiresRelock(PostgrestError(code:nil,message:"Admin session revoked")), "revoked session clears parent state")
        check(!HomeAdminAuthorizationFailure.requiresRelock(HouseholdHubError.offline), "offline does not invent server revocation")
        let beforeLive = SDKProbe.accesses
        do { _ = try await SupabaseHomeAdminPINTransport().unlock(homeID:home,pin:"1234",contract:.legacy); preconditionFailure("retired contract gate") }
        catch HomeAdminSessionError.contractUnavailable { count += 1 }
        check(SDKProbe.accesses == beforeLive && HomeAdminPINContract.installed == .v2, "official V2 selection rejects legacy before SDK access")
        print("Restricted hub / Parent PIN: \(count) deterministic assertions passed")
    }
}
