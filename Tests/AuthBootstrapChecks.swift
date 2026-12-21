import Foundation

@main struct AuthBootstrapChecks {
    @MainActor static func main() async throws {
        var count=0
        func check(_ condition:Bool,_ label:String){precondition(condition,label);count+=1}
        let project="czddjigvnliclcjyxqoc", user=UUID(), sid=UUID(), now=Date()
        func token(role:String="homey_household_hub",subject:UUID?=nil,session:UUID?=sid,
                   issuer:String?=nil,expiry:Date?=nil)->String {
            var data:[String:Any]=["role":role,"sub":(subject ?? user).uuidString,
                "iss":issuer ?? "https://\(project).supabase.co/auth/v1","exp":(expiry ?? now.addingTimeInterval(3600)).timeIntervalSince1970]
            if let session {data["session_id"]=session.uuidString}
            return "header."+(try! JSONSerialization.data(withJSONObject:data)).base64EncodedString()+".signature"
        }
        func candidate(_ jwt:String?=nil,role:String?="homey_household_hub")->Session {
            Session(user:User(id:user,role:role),accessToken:jwt ?? token())
        }
        func isolated(_ auth:AuthenticationService,_ label:String) {
            check(auth.profileCalls==0 && auth.currentUser==nil,label+": no profile/Home fallback")
            check(auth.authenticationState == .restrictedUnavailable,label+": unavailable state")
        }
        let restricted=AuthenticationService(candidate())
        await restricted.apply(candidate())
        isolated(restricted,"gates OFF genuine restricted user")
        check(restricted.householdHubPrincipal?.userID==user && restricted.client.auth.lookups==1,"server lookup precedes validated restricted publication")
        check(restricted.verification.emails.isEmpty,"restricted never enters personal email onboarding")
        check(restricted.deviceUnlock.bound==[user],"local protection binds only after server identity validation")
        // Both independent readiness prerequisites are required; test booleans grant no remote capability.
        for (hook,enrollment) in [(true,false),(false,true),(true,true)] {
            HouseholdHubActivation.authHookVerified=hook;HouseholdHubActivation.enrollmentEnabled=enrollment
            let auth=AuthenticationService(candidate());await auth.apply(candidate())
            check(auth.profileCalls==0 && auth.currentUser==nil,"no personal bootstrap at any readiness combination")
            check(auth.authenticationState == (hook && enrollment ? .authenticated:.restrictedUnavailable),"independent routing prerequisites")
        }
        HouseholdHubActivation.authHookVerified=false;HouseholdHubActivation.enrollmentEnabled=false
        for (jwt,role) in [
            (token(expiry:now.addingTimeInterval(-1)),"homey_household_hub"),
            (token(issuer:"https://wrong.supabase.co/auth/v1"),"homey_household_hub"),
            (token(subject:UUID()),"homey_household_hub"),
            (token(session:nil),"homey_household_hub"),
            (token(role:"service_role"),"service_role"),
            ("malformed","homey_household_hub"),
            (token(),"authenticated"),
            (token(role:"authenticated"),"homey_household_hub")
        ] {
            let value=candidate(jwt,role:role);let auth=AuthenticationService(value);await auth.apply(value)
            isolated(auth,"invalid role/project/subject/SID/expiry boundary")
        }
        let unverified=candidate();let unconfirmed=AuthenticationService(unverified)
        unconfirmed.client.auth.serverUser.emailConfirmedAt=nil
        await unconfirmed.apply(unverified);isolated(unconfirmed,"unconfirmed restricted Auth user")
        check(unconfirmed.verification.emails.isEmpty,"unconfirmed restricted does not show personal verification UI")
        let denied=AuthenticationService(candidate());denied.client.auth.response={throw URLError(.userAuthenticationRequired)}
        await denied.apply(candidate());isolated(denied,"server rejected/revoked user")
        let mismatched=AuthenticationService(candidate());mismatched.client.auth.serverUser.id=UUID()
        await mismatched.apply(candidate());isolated(mismatched,"server user identity mismatch")
        let activeChanged=AuthenticationService(candidate());activeChanged.client.auth.response={
            activeChanged.client.auth.currentSession=candidate(token(session:UUID()))
            return User(id:user,role:"homey_household_hub")
        }
        await activeChanged.apply(candidate());isolated(activeChanged,"SID changed during server await")
        let roleChanged=AuthenticationService(candidate());roleChanged.client.auth.response={
            roleChanged.client.auth.currentSession=candidate(token(role:"authenticated"),role:"authenticated")
            return User(id:user,role:"homey_household_hub")
        }
        await roleChanged.apply(candidate());isolated(roleChanged,"role changed during server await")
        let personalValue=candidate(token(role:"authenticated"),role:"authenticated")
        let personal=AuthenticationService(personalValue);await personal.apply(personalValue)
        check(personal.profileCalls==1 && personal.currentUser?.id==user && personal.authenticationState == .authenticated,"ordinary account initializes profile exactly once")
        check(personal.householdHubPrincipal==nil && personal.deviceUnlock.bound==[user],"ordinary account identity/local protection retained")
        let personalVerify=AuthenticationService(personalValue);personalVerify.client.auth.serverUser.emailConfirmedAt=nil
        await personalVerify.apply(personalValue)
        check(personalVerify.authenticationState == .emailVerificationRequired && personalVerify.profileCalls==0,"ordinary unconfirmed email flow preserved")
        let profileRetry=AuthenticationService(personalValue);profileRetry.profileFailure=true;await profileRetry.apply(personalValue)
        check(profileRetry.authenticationState == .profileInitializationRequired && profileRetry.currentUser==nil,"ordinary profile failure remains recoverable")
        // A known restricted context cannot reuse a parent/personal role after refresh.
        restricted.client.auth.currentSession=personalValue;restricted.client.auth.serverUser=personalValue.user
        await restricted.apply(personalValue);isolated(restricted,"restricted-to-personal downgrade")
        let delayed=AuthenticationService(candidate());var continuation:CheckedContinuation<User,Error>?
        delayed.client.auth.response={try await withCheckedThrowingContinuation{continuation=$0}}
        let task=Task{await delayed.apply(candidate())}
        while continuation==nil {await Task.yield()}
        delayed.authRevision=2;delayed.authenticationState = .unauthenticated
        continuation!.resume(returning:User(id:user,role:"homey_household_hub"));await task.value
        check(delayed.authenticationState == .unauthenticated && delayed.profileCalls==0 && delayed.householdHubPrincipal==nil,"late lookup cannot republish after logout/revision change")
        let lateProfile=AuthenticationService(personalValue);lateProfile.profileResponse={
            lateProfile.client.auth.currentSession=personalValueWithNewSID(personalValue,token:token(role:"authenticated",session:UUID()))
        }
        await lateProfile.apply(personalValue)
        check(lateProfile.currentUser==nil && lateProfile.authenticationState != .authenticated,"profile response cannot publish into a changed SDK SID")
        let reclassified=AuthenticationService(personalValue)
        reclassified.session=personalValue;reclassified.currentUser=UserProfile(id:user);reclassified.authenticationState = .authenticated
        reclassified.profileResponse={reclassified.client.auth.currentSession=candidate()}
        await reclassified.apply(personalValue)
        check(reclassified.currentUser==nil && reclassified.authenticationState == .restrictedUnavailable,"role change during profile await removes old personal UI and never publishes profile")
        print("PASS: \(count) actual Auth bootstrap assertions; synthetic SDK only")
    }
    static func personalValueWithNewSID(_ session:Session,token:String)->Session {Session(user:session.user,accessToken:token)}
}
