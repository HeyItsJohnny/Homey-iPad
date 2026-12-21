import Foundation

@MainActor final class PINMemoryDeadlines: HomeAdminLockoutStoring {
    var values: [String: Date] = [:]
    func deadline(key: String) -> Date? { values[key] }
    func set(_ deadline: Date?, key: String) { values[key] = deadline }
}

@main struct ParentPINSuccessorChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ ok: Bool, _ label: String) { precondition(ok, label); count += 1 }
        let mode = CommandLine.arguments[1]
        check(HomeAdminPINContract.installed == .v2, "official PIN V2 routing in every configuration")
        let name = "unlock_home_admin_v2"
        let home = UUID(), admin = UUID(), now = Date()
        func rows(_ value: [[String: Any]]) -> Data { try! JSONSerialization.data(withJSONObject: value) }
        func success(expiry: Date? = nil) -> Data {
            var value: [String: Any] = ["session_token":"synthetic-parent-token", "admin_user_id":admin.uuidString,
                "admin_role":"admin", "admin_display_name":"Synthetic Parent",
                "expires_at":ISO8601DateFormatter().string(from: expiry ?? now.addingTimeInterval(240))]
            value["outcome"] = "ok"; value["retry_after"] = NSNull()
            return rows([value])
        }
        let service = HomeAdminSessionService(now: { now })
        SDKProbe.response = { success() }
        let session = try await service.unlock(homeID:home,pin:"1234")
        check(session.adminUserID == admin && session.role == .admin, "only server response authorizes")
        check(SDKProbe.names == [name], "native transport exact selected RPC")
        let params = try JSONSerialization.jsonObject(with:SDKProbe.payloads.last!) as! [String:String]
        check(params == ["requested_home_id":home.uuidString,"requested_pin":"1234"], "unchanged request keys")
        let other: HomeAdminPINContract = .legacy
        let before = SDKProbe.names.count
        do { _ = try await SupabaseHomeAdminPINTransport().unlock(homeID:home,pin:"1234",contract:other); preconditionFailure("contract gate") }
        catch HomeAdminSessionError.contractUnavailable { count += 1 }
        check(SDKProbe.names.count == before, "unselected RPC blocked before SDK request")
        for code in ["PGRST202", "42883", "0A000", "42501"] {
            SDKProbe.response = { throw PostgrestError(code:code,message:"Synthetic backend denial") }
            let calls = SDKProbe.names.count
            do { _ = try await service.unlock(homeID:home,pin:"1234"); preconditionFailure("backend failure") }
            catch HomeAdminSessionError.serviceUnavailable { check(["PGRST202","42883"].contains(code), "missing V2 has service unavailable message") }
            catch HomeAdminSessionError.clientUpdateRequired { check(code == "0A000", "retired legacy update required") }
            catch HomeAdminSessionError.unlockFailed { check(code == "42501", "other backend denial fails closed") }
            check(SDKProbe.names.count == calls + 1 && SDKProbe.names.last == name, "failure never probes/falls back/retries")
        }
        SDKProbe.response = { throw URLError(.timedOut) }
        let controller = HomeAdminAccessController(service:service,lockouts:PINMemoryDeadlines(),now:{now})
        controller.scope(to:home); controller.scopeRequester("synthetic.account.sid")
        await controller.unlock(homeID:home,pin:"1234")
        check(controller.state == .locked && controller.errorMessage != nil, "uncertain response never unlocks")
        SDKProbe.response = { success(expiry:now.addingTimeInterval(-10)) }
        await controller.unlock(homeID:home,pin:"1234")
        check(controller.state == .locked, "expired response rejected")
        SDKProbe.response = { Data("[]".utf8) }
        await controller.unlock(homeID:home,pin:"1234")
        check(controller.state == .locked, "empty/malformed success rejected")
        for change in 0..<3 {
            SDKProbe.session = SDKSession()
            SDKProbe.response = {
                if change == 0 { SDKProbe.session?.sid = UUID() }
                if change == 1 { SDKProbe.session?.user.id = UUID() }
                if change == 2 { SDKProbe.session = nil }
                return success()
            }
            await controller.unlock(homeID:home,pin:"1234")
            check(controller.state == .locked, "native transport rejects changed account/SID/logout after await")
        }
        SDKProbe.session = SDKSession()
        SDKProbe.response = { rows([["outcome":"incorrect_pin"]]) }
        do { _ = try await service.unlock(homeID:home,pin:"1234"); preconditionFailure("incorrect") }
        catch HomeAdminSessionError.incorrectPIN { count += 1 }
        let retry = ISO8601DateFormatter().string(from:now.addingTimeInterval(900))
        SDKProbe.response = { rows([["outcome":"locked","retry_after":retry]]) }
        await controller.unlock(homeID:home,pin:"1234")
        let lockoutCalls = SDKProbe.names.count
        await controller.unlock(homeID:home,pin:"1234")
        check(controller.state == .locked && controller.retryAfter != nil && SDKProbe.names.count == lockoutCalls, "server lockout prevents automatic resubmission")
        controller.scopeRequester("another.synthetic.sid")
        check(controller.retryAfter == nil, "deadline scoped to requester")
        var pending: CheckedContinuation<Data, Error>?
        SDKProbe.response = { try await withCheckedThrowingContinuation { pending = $0 } }
        let task = Task { await controller.unlock(homeID:home,pin:"1234") }
        while pending == nil { await Task.yield() }
        let calls = SDKProbe.names.count
        await controller.unlock(homeID:home,pin:"1234")
        check(SDKProbe.names.count == calls, "duplicate unlock suppressed")
        controller.scope(to:UUID())
        // Late success must be revoked; use an inert result for the best-effort lock RPC.
        SDKProbe.response = { Data() }
        pending!.resume(returning:success()); await task.value
        check(controller.state == .locked && SDKProbe.names.last == "lock_home_admin_session", "Home switch rejects and revokes late success")
        check(HouseholdHubActivation.pinV2Authoritative && HouseholdHubActivation.enrollmentEnabled && HouseholdHubActivation.authHookVerified, "reviewed restricted activation preserves independent ordinary V2 service")
        check(!WeeklyTasksActivation.hostedReadsEnabled && !WeeklyTasksActivation.completionEnabled && !WeeklyTasksActivation.approvalsEnabled, "successor leaves Weekly Tasks disabled")
        print("\(mode): \(count) actual PIN transport/service/controller assertions passed")
    }
}
