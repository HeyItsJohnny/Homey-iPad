import Foundation

@MainActor final class ApprovalPINFixture: HomeAdminPINTransport {
    var role = "owner"
    let admin: UUID
    let expiration: Date
    var locks = 0
    init(admin: UUID, expiration: Date) { self.admin=admin;self.expiration=expiration }
    func unlock(homeID: UUID, pin: String, contract: HomeAdminPINContract) async throws -> Data {
        try JSONSerialization.data(withJSONObject: [["outcome":"ok","session_token":"fixture-parent-session",
            "admin_user_id":admin.uuidString,"admin_role":role,"admin_display_name":"Sample Parent",
            "expires_at":ISO8601DateFormatter().string(from:expiration)]])
    }
    func lock(homeID: UUID, token: String) async { locks += 1 }
}
@MainActor final class ApprovalFixture: RestrictedApprovalServing {
    var reads = 0, reviews: [(UUID,RestrictedReviewDecision)] = []
    var pageBody: (RestrictedApprovalContext,HomeAdminSession,RestrictedApprovalCursor?) async throws -> RestrictedApprovalPage = { _,_,_ in throw RestrictedApprovalError.offline }
    var reviewBody: (UUID,RestrictedReviewDecision) async throws -> UUID = { _,_ in UUID() }
    func page(context: RestrictedApprovalContext, session: HomeAdminSession, after: RestrictedApprovalCursor?) async throws -> RestrictedApprovalPage {
        reads += 1; return try await pageBody(context,session,after)
    }
    func review(context: RestrictedApprovalContext, session: HomeAdminSession, submission: UUID, decision: RestrictedReviewDecision) async throws -> UUID {
        reviews.append((submission,decision));return try await reviewBody(submission,decision)
    }
}
@MainActor final class ApprovalMemoryLockouts: HomeAdminLockoutStoring {
    var dates: [String:Date] = [:]
    func deadline(key: String) -> Date? { dates[key] }
    func set(_ deadline: Date?, key: String) { dates[key]=deadline }
}

@main struct RestrictedParentApprovalChecks {
    @MainActor static func main() async throws {
        var checks=0
        func check(_ condition: @autoclosure () -> Bool, _ text: String) { precondition(condition(),text);checks += 1 }
        func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject:object,options:[.sortedKeys]) }
        let instant=ISO8601DateFormatter().date(from:"2026-12-12T20:00:00Z")!
        var clock=instant
        let home=UUID(),user=UUID(),sid=UUID(),admin=UUID(),occurrence=UUID(),child=UUID()
        let context=RestrictedApprovalContext(principal:.init(project:"czddjigvnliclcjyxqoc",userID:user,sessionID:sid,authExpiresAt:instant.addingTimeInterval(3600)),
            homeID:home,accountGeneration:UUID(),enrollmentGeneration:UUID())
        let pin=ApprovalPINFixture(admin:admin,expiration:instant.addingTimeInterval(300))
        let parent=HomeAdminAccessController(service:HomeAdminSessionService(transport:pin,contract:.v2,now:{clock}),lockouts:ApprovalMemoryLockouts(),now:{clock})
        parent.scope(to:home);parent.scopeRequester("fixture-account.session")
        let server=ApprovalFixture()
        var boardRefreshes=0
        let model=RestrictedApprovalModel(service:server,now:{clock},refreshBoard:{_ in boardRefreshes += 1})
        let arbitrary=HomeAdminSession(token:"device-completion-capability-is-not-a-parent-session",adminUserID:admin,role:.owner,displayName:"Sample",expiresAt:pin.expiration)
        await model.configure(context:context,session:arbitrary,parent:parent,generation:parent.authorizationGeneration)
        check(server.reads == 0 && model.rows.isEmpty && !model.hasLoaded,"PIN required; capability alone cannot read")
        await parent.unlock(homeID:home,pin:"1234")
        guard case .unlocked(let session)=parent.state else { preconditionFailure("fixture V2 decode") }
        check(parent.hasSession(session,homeID:home,generation:parent.authorizationGeneration),"existing verified controller session")
        func item(_ index:Int, photo:Bool=false) -> [String:Any] {
            ["submission_id":String(format:"a1000000-0000-0000-0000-%012d",index),"occurrence_id":occurrence.uuidString,
             "assignee_user_id":index == 1 ? child.uuidString : String(format:"a2000000-0000-0000-0000-%012d",index),
             "assignee_display_name":"Sample Child \(index)","title":"Prepare backpack","item_type":"task",
             "submission_status":"pending","assignment_status":"awaiting_approval","points":3,
             "submitted_at":ISO8601DateFormatter().string(from:instant.addingTimeInterval(Double(index-1000))),
             "requires_approval":true,"requires_photo":photo,"evidence_status":photo ? "unavailable":"not_required"]
        }
        func envelope(_ items:[[String:Any]], scope:RestrictedApprovalContext?=nil, token:HomeAdminSession?=nil, next:Any=NSNull()) -> [String:Any] {
            let c=scope ?? context,s=token ?? session
            return ["contract_version":1,"home_id":c.homeID.uuidString,"requester_user_id":c.principal.userID.uuidString,
                "requester_session_id":c.principal.sessionID.uuidString,"admin_user_id":s.adminUserID.uuidString,"admin_role":s.role.rawValue,
                "parent_expires_at":ISO8601DateFormatter().string(from:s.expiresAt),"timezone":"America/Los_Angeles","items":items,"next_cursor":next]
        }
        func page(_ items:[[String:Any]], scope:RestrictedApprovalContext?=nil, token:HomeAdminSession?=nil, next:Any=NSNull()) throws -> RestrictedApprovalPage {
            try JSONDecoder().decode(RestrictedApprovalPage.self,from:json(envelope(items,scope:scope,token:token,next:next)))
        }
        let first=try page([item(1),item(2)])
        _=try first.validate(context:context,session:session,after:nil,now:clock)
        check(first.items.count == 2 && first.items[0].occurrence_id == first.items[1].occurrence_id,"same occurrence, separate submissions")
        check(first.items[0].assignee_user_id != first.items[1].assignee_user_id && first.items[0].id != first.items[1].id,"child/submission identity")
        let params=RestrictedApprovalReadParameters(sessionToken:session.token,after:nil)
        let readJSON=try JSONSerialization.jsonObject(with:JSONEncoder().encode(params)) as! [String:Any]
        check(Set(readJSON.keys)==["requested_session_token","requested_page_size","requested_after_submitted_at","requested_after_submission_id"],"exact proposed read args; no capability/Home selector")
        check(readJSON["requested_page_size"] as? Int == 25 && readJSON["requested_after_submitted_at"] is NSNull && readJSON["requested_after_submission_id"] is NSNull,"bounded first page and explicit cursor nulls")
        let cursor=first.items.last!.cursor
        let later=try JSONSerialization.jsonObject(with:JSONEncoder().encode(RestrictedApprovalReadParameters(sessionToken:session.token,after:cursor))) as! [String:Any]
        check(later["requested_after_submitted_at"] as? String == cursor.submitted_at,"cursor precision preserved")
        for decision in [RestrictedReviewDecision.approved,.needsRedo] {
            let payload=try JSONSerialization.jsonObject(with:JSONEncoder().encode(RestrictedApprovalReviewParameters(homeID:home,sessionToken:session.token,submissionID:first.items[0].id,decision:decision))) as! [String:Any]
            check(Set(payload.keys)==["requested_home_id","requested_session_token","requested_submission_id","requested_decision","requested_admin_note","requested_points_awarded"],"existing six review args")
            check(payload["requested_decision"] as? String == decision.rawValue && payload["requested_submission_id"] as? String == first.items[0].id.uuidString,"exact selected submission/decision")
            check(payload["requested_points_awarded"] is NSNull && payload["requested_admin_note"] is NSNull,"backend points only, no local adjustment")
        }
        for (key,value) in [("contract_version",2 as Any),("home_id",UUID().uuidString),("requester_user_id",UUID().uuidString),("requester_session_id",UUID().uuidString),("admin_user_id",UUID().uuidString),("admin_role","member"),("timezone","invalid/zone"),("parent_expires_at","invalid")] {
            var invalid=envelope([item(1)]);invalid[key]=value
            do { let p=try JSONDecoder().decode(RestrictedApprovalPage.self,from:json(invalid));_=try p.validate(context:context,session:session,after:nil,now:clock);preconditionFailure("invalid echo: \(key)") } catch { checks += 1 }
        }
        var missingCursor=envelope([]);missingCursor.removeValue(forKey:"next_cursor")
        do { _=try JSONDecoder().decode(RestrictedApprovalPage.self,from:json(missingCursor));preconditionFailure("missing cursor contract") } catch { checks += 1 }
        for rows in [[item(1),item(1)],(1...26).map{item($0)}] {
            do { let p=try page(rows);_=try p.validate(context:context,session:session,after:nil,now:clock);preconditionFailure("page bound/duplicate") } catch { checks += 1 }
        }
        for (key,value) in [("assignment_status","completed" as Any),("submission_status","approved"),("requires_approval",false),("points",-1),("evidence_status","unavailable")] {
            var invalid=item(1);invalid[key]=value
            do { let p=try page([invalid]);_=try p.validate(context:context,session:session,after:nil,now:clock);preconditionFailure("invalid pending item") } catch { checks += 1 }
        }
        let native=SupabaseRestrictedApprovalService()
        #if DISABLED_GATES
        do { _=try await native.page(context:context,session:session,after:nil);preconditionFailure("undeployed read") } catch RestrictedApprovalError.unavailable { checks += 1 }
        do { _=try await native.review(context:context,session:session,submission:first.items[0].id,decision:.approved);preconditionFailure("undeployed review") } catch RestrictedApprovalError.unavailable { checks += 1 }
        do { _=try await RestrictedHubParentPINService(context:context).unlock(homeID:home,pin:"1234");preconditionFailure("V2 not installed") } catch HomeAdminSessionError.contractUnavailable { checks += 1 }
        check(SDKProbe.accesses == 0,"all gates before SDK access; no fallback tables/legacy PIN")
        check(!RestrictedApprovalActivation.readContractInstalled && !RestrictedApprovalActivation.queueReadsEnabled && !RestrictedApprovalActivation.reviewEnabled && !RestrictedApprovalActivation.available,"Debug/Release gates immutable off")
        #else
        do { _ = try await native.page(context: context, session: session, after: nil); preconditionFailure("expired parent accepted") } catch RestrictedApprovalError.locked { checks += 1 }
        do { _ = try await native.review(context: context, session: session, submission: first.items[0].id, decision: .approved); preconditionFailure("expired parent reviewed") } catch RestrictedApprovalError.locked { checks += 1 }
        check(SDKProbe.accesses == 0, "expired parent denied before SDK even with active gates")
        do { _ = try await RestrictedHubParentPINService(context: context).unlock(homeID: home, pin: "1234"); preconditionFailure("missing SDK session accepted") } catch AuthError.sessionMissing { checks += 1 }
        check(RestrictedApprovalActivation.available && RestrictedApprovalActivation.reviewEnabled, "reviewed active reader/review gates")
        #endif
        for message in ["Removed parent membership","Requester no longer a Home member","Wrong Home","Revoked parent token"] {
            check(SupabaseRestrictedApprovalService.failure(PostgrestError(code:"42501",message:message),mutation:false) as? RestrictedApprovalError == .locked,"permission denial always relocks")
        }
        check(SupabaseRestrictedApprovalService.failure(PostgrestError(code:"PGRST202",message:"Missing RPC"),mutation:false) as? RestrictedApprovalError == .unavailable,"missing read contract fails closed")
        var pending=[item(1),item(2)]
        server.pageBody={c,s,_ in try page(pending,scope:c,token:s)}
        server.reviewBody={id,_ in pending.removeAll { UUID(uuidString:$0["submission_id"] as! String)==id };return UUID()}
        await model.configure(context:context,session:session,parent:parent,generation:parent.authorizationGeneration)
        check(model.hasLoaded && model.rows.count == 2 && model.rows.allSatisfy{$0.points==3},"protected queue after PIN")
        let selected=model.rows[0], other=model.rows[1]
        await model.review(selected.id,decision:.approved)
        check(server.reviews.last?.0 == selected.id && server.reviews.last?.1 == .approved,"approve exact selected pending submission")
        check(model.rows.map(\.id)==[other.id] && model.rows[0].points==3,"authoritative removal; other child untouched/no optimistic points")
        check(boardRefreshes==1,"board reloaded after approval")
        await model.review(other.id,decision:.needsRedo)
        check(server.reviews.last?.1 == .needsRedo && model.rows.isEmpty && boardRefreshes==2,"redo refreshes queue/board without local points")
        pending=[item(1,photo:true)];await model.refresh()
        let beforePhoto=server.reviews.count
        await model.review(selected.id,decision:.approved);await model.review(selected.id,decision:.needsRedo)
        check(server.reviews.count==beforePhoto && model.message==RestrictedApprovalError.photoUnavailable.localizedDescription,"photo decisions unavailable until validated read")
        pending=[item(1)];await model.refresh()
        var delayedReview:CheckedContinuation<UUID,Error>?
        server.reviewBody={_,_ in try await withCheckedThrowingContinuation{delayedReview=$0}}
        let operation=Task{await model.review(selected.id,decision:.approved)}
        while delayedReview==nil{await Task.yield()}
        let beforeDuplicate=server.reviews.count
        await model.review(selected.id,decision:.needsRedo)
        check(server.reviews.count==beforeDuplicate && model.processing.contains(selected.id),"duplicate approve/redo taps suppressed")
        check(model.rows[0].points==3 && model.rows[0].assignment_status == .awaitingApproval,"no optimistic points or assignment status")
        pending=[];delayedReview!.resume(returning:UUID());await operation.value
        check(model.rows.isEmpty && model.processing.isEmpty,"confirmed server reload after review")
        pending=[item(1)];await model.refresh()
        server.reviewBody={id,_ in pending=[];throw RestrictedApprovalError.uncertain}
        let beforeLost=server.reviews.count
        await model.review(selected.id,decision:.approved)
        await model.review(selected.id,decision:.approved)
        check(server.reviews.count==beforeLost+1 && model.rows.isEmpty,"lost committed response reconciles, no mutation replay")
        check(model.message==RestrictedApprovalError.uncertain.localizedDescription,"uncertain response never claims local success")
        pending=[item(1)];await model.refresh()
        server.reviewBody={_,_ in throw RestrictedApprovalError.uncertain}
        server.pageBody={_,_,_ in throw RestrictedApprovalError.offline}
        await model.review(selected.id,decision:.approved)
        check(model.rows.isEmpty && model.uncertain.contains(selected.id),"offline reconciliation clears private rows and blocks retry")
        server.pageBody={c,s,_ in try page(pending,scope:c,token:s)}
        await model.refresh();check(model.rows.count==1 && model.uncertain.isEmpty,"explicit successful reconciliation permits a deliberate pending-state retry")
        var database=(1...225).map{item($0)}
        server.pageBody={c,s,after in
            let start=after.flatMap { cursor in database.firstIndex { UUID(uuidString:$0["submission_id"] as! String)==cursor.submission_id }.map{$0+1} } ?? 0
            let batch=Array(database.dropFirst(start).prefix(25))
            let next:Any=start+batch.count<database.count ? ["submitted_at":batch.last!["submitted_at"]!,"submission_id":batch.last!["submission_id"]!] : NSNull()
            return try page(batch,scope:c,token:s,next:next)
        }
        await model.refresh()
        check(model.rows.count==25 && model.canLoadMore,"bounded first page")
        for _ in 0..<7{await model.loadMore()}
        check(model.rows.count==200 && model.limitReached && !model.canLoadMore,"client page cap explicit, no unbounded queue")
        let beforeLimit=server.reads;await model.loadMore();check(server.reads==beforeLimit,"no ninth page past cap")
        database=[item(1),item(2)];await model.refresh()
        let badCursor=RestrictedApprovalCursor(submitted_at:first.items[1].submitted_at,submission_id:UUID())
        do { let p=try page([item(1)],next:["submitted_at":badCursor.submitted_at,"submission_id":badCursor.submission_id.uuidString]);_=try p.validate(context:context,session:session,after:nil,now:clock);preconditionFailure("wrong last cursor") } catch { checks += 1 }
        server.pageBody={c,s,_ in try page([item(1)],scope:c,token:s,next:["submitted_at":first.items[0].submitted_at,"submission_id":first.items[0].id.uuidString])}
        await model.refresh();await model.loadMore()
        check(model.rows.isEmpty && model.message==RestrictedApprovalError.invalidResponse.localizedDescription,"duplicate/repeated pagination fails without partial success")
        var delayedPage:CheckedContinuation<RestrictedApprovalPage,Error>?
        server.pageBody={_,_,_ in try await withCheckedThrowingContinuation{delayedPage=$0}}
        let oldRead=Task{await model.refresh()}
        while delayedPage==nil{await Task.yield()}
        model.invalidate();parent.lock()
        delayedPage!.resume(returning:first);await oldRead.value
        check(model.rows.isEmpty && parent.state == .locked,"background/relock ignores late protected result")
        await parent.unlock(homeID:home,pin:"1234")
        guard case .unlocked(let renewed)=parent.state else{preconditionFailure("renewed PIN")}
        server.pageBody={c,s,_ in try page([item(1)],scope:c,token:s)}
        await model.configure(context:context,session:renewed,parent:parent,generation:parent.authorizationGeneration)
        delayedReview=nil;server.reviewBody={_,_ in try await withCheckedThrowingContinuation{delayedReview=$0}}
        let lateMutation=Task{await model.review(selected.id,decision:.approved)}
        while delayedReview==nil{await Task.yield()}
        let oldBoardRefreshes=boardRefreshes
        model.invalidate();parent.scopeRequester("different-account-session")
        delayedReview!.resume(returning:UUID());await lateMutation.value
        check(model.rows.isEmpty && boardRefreshes==oldBoardRefreshes,"stale review cannot refresh new scope or publish success")
        await parent.unlock(homeID:home,pin:"1234")
        guard case .unlocked(let finalSession)=parent.state else{preconditionFailure("final PIN")}
        server.pageBody={_,_,_ in throw RestrictedApprovalError.locked}
        await model.configure(context:context,session:finalSession,parent:parent,generation:parent.authorizationGeneration)
        check(parent.state == .locked && model.rows.isEmpty,"revoked/removed parent relocks interface")
        await parent.unlock(homeID:home,pin:"1234")
        guard case .unlocked(let homeSession)=parent.state else{preconditionFailure("Home PIN")}
        var wrong=envelope([item(1)],token:homeSession);wrong["home_id"]=UUID().uuidString
        let wrongPage=try JSONDecoder().decode(RestrictedApprovalPage.self,from:json(wrong))
        server.pageBody={_,_,_ in wrongPage}
        await model.configure(context:context,session:homeSession,parent:parent,generation:parent.authorizationGeneration)
        check(parent.state == .locked && model.rows.isEmpty,"wrong Home relocks before publication")
        let changedScopes = [
            RestrictedApprovalContext(principal:context.principal,homeID:home,accountGeneration:UUID(),enrollmentGeneration:context.enrollmentGeneration),
            RestrictedApprovalContext(principal:context.principal,homeID:home,accountGeneration:context.accountGeneration,enrollmentGeneration:UUID()),
            RestrictedApprovalContext(principal:.init(project:context.principal.project,userID:user,sessionID:UUID(),authExpiresAt:context.principal.authExpiresAt),homeID:home,accountGeneration:context.accountGeneration,enrollmentGeneration:context.enrollmentGeneration)
        ]
        for changed in changedScopes {
            await parent.unlock(homeID:home,pin:"1234")
            guard case .unlocked(let scopedSession)=parent.state else{preconditionFailure("scoped PIN")}
            server.pageBody={c,s,_ in try page([item(1)],scope:c,token:s)}
            await model.configure(context:context,session:scopedSession,parent:parent,generation:parent.authorizationGeneration)
            let reads=server.reads
            await model.configure(context:changed,session:scopedSession,parent:parent,generation:parent.authorizationGeneration)
            check(parent.state == .locked && model.rows.isEmpty && server.reads==reads,"new account/enrollment/Auth session requires fresh parent authorization")
        }
        await parent.unlock(homeID:home,pin:"1234")
        guard case .unlocked(let expiredSession)=parent.state else{preconditionFailure("expiry PIN")}
        server.pageBody={c,s,_ in try page([item(1)],scope:c,token:s)}
        await model.configure(context:context,session:expiredSession,parent:parent,generation:parent.authorizationGeneration)
        clock=instant.addingTimeInterval(301)
        await model.review(selected.id,decision:.approved)
        check(parent.state == .locked && model.rows.isEmpty,"expired token relocks on action")
        clock=instant
        await parent.unlock(homeID:home,pin:"1234")
        guard case .unlocked(let raceSession)=parent.state else{preconditionFailure("race PIN")}
        server.pageBody={c,s,_ in try page([item(1)],scope:c,token:s)}
        await model.configure(context:context,session:raceSession,parent:parent,generation:parent.authorizationGeneration)
        delayedPage=nil
        server.pageBody={_,_,_ in try await withCheckedThrowingContinuation{delayedPage=$0}}
        let deniedRead=Task{await model.refresh()}
        while delayedPage==nil{await Task.yield()}
        server.pageBody={c,s,_ in try page([item(1)],scope:c,token:s)}
        await model.refresh()
        delayedPage!.resume(throwing:RestrictedApprovalError.locked);await deniedRead.value
        check(parent.state == .locked && model.rows.isEmpty,"same-token delayed authorization denial cannot be hidden by newer read")
        pin.role="member";await parent.unlock(homeID:home,pin:"1234")
        check(parent.state == .locked,"nonadmin PIN response cannot grant review")
        print("Restricted parent approvals: \(checks) deterministic assertions passed")
    }
}
