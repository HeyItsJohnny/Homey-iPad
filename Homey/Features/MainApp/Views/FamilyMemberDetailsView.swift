import SwiftUI

struct FamilyMemberDetailsView: View {
    @EnvironmentObject private var homes: HomeService
    @EnvironmentObject private var authentication: AuthenticationService
    @Environment(\.dismiss) private var dismiss
    let member: FamilyMemberRecord
    let canManage: Bool
    let onSaved: () -> Void
    @State private var editing = false
    var body: some View {
        NavigationStack {
            Form {
                Text(member.displayName).font(.title2).fixedSize(horizontal: false, vertical: true)
                Text(member.loginConnected ? "Login Connected" : "No Login Connected")
                LabeledContent("Role", value: member.role.displayName)
                if let data = member.avatarData, let image = FamilyMemberPhoto.preview(data) {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: 80, height: 80).accessibilityLabel("Profile Photo")
                }
                if canManage { Button("Edit Family Member") { editing = true } }
            }
            .scrollContentBackground(.hidden).background(HomeyTheme.backgroundPrimary)
            .navigationTitle("Family Member Details")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $editing) {
                FamilyMemberEditorView(homeID: member.homeID, member: member) { onSaved(); dismiss() }
            }
            .onChange(of: homes.recipeSaveGeneration) { _, _ in dismiss() }
            .onChange(of: authentication.recipeSaveGeneration) { _, _ in dismiss() }
        }.privacySensitive()
    }
}
