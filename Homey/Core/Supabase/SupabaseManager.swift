import Foundation
import Supabase

final class SupabaseManager {
    static let shared = SupabaseManager()

    let client: SupabaseClient

    private init() {
        client = SupabaseClient(
            supabaseURL: AppConfiguration.supabaseURL,
            supabaseKey: AppConfiguration.supabasePublishableKey,
            options: SupabaseClientOptions(auth: .init(flowType: .pkce),
                global: .init(session: FamilyHubQROneAttemptNetwork.sharedClientSession()))
        )
    }
}
