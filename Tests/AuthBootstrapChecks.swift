import Foundation
@main struct AuthBootstrapChecks {
 @MainActor static func main() async throws {
  let user = UUID(), sid = UUID()
  func token(role: String = "authenticated", session: UUID? = nil) -> String {
   let body: [String: Any] = ["sub":user.uuidString,"session_id":(session ?? sid).uuidString,"role":role,"iss":"https://czddjigvnliclcjyxqoc.supabase.co/auth/v1","exp":Date().addingTimeInterval(3600).timeIntervalSince1970]
   return "header." + (try! JSONSerialization.data(withJSONObject:body)).base64EncodedString() + ".signature"
  }
  let session = Session(user: User(id:user,role:"authenticated"),accessToken:token())
  let auth = AuthenticationService(session)
  await auth.apply(session)
  precondition(auth.authenticationState == .authenticated && auth.currentUser?.id == user && auth.profileCalls == 1)
  let failed = AuthenticationService(session); failed.profileFailure = true
  await failed.apply(session); precondition(failed.authenticationState == .profileInitializationRequired)
  let changed = AuthenticationService(session)
  changed.client.auth.response = { changed.client.auth.currentSession = Session(user:session.user,accessToken:token(session:UUID())); return session.user }
  await changed.apply(session); precondition(changed.currentUser == nil && changed.profileCalls == 0)
  let old = Session(user:User(id:user,role:"homey_household_hub"),accessToken:token(role:"homey_household_hub"))
  let legacy = AuthenticationService(old); await legacy.apply(old)
  precondition(legacy.authenticationState == .unauthenticated && legacy.profileCalls == 0)
  print("PASS: normal account bootstrap, recoverable profile failure, changed session rejection, obsolete device session rejected")
 }
}
