import Foundation

/// Reviewed Family Members backend installed and verified; coordinated production client activation.
nonisolated enum FamilyMembersActivation {
    static let backendInstalled = true
    static var assigneeRPC: String { backendInstalled ? "get_family_chore_members" : "get_home_members" }
}

