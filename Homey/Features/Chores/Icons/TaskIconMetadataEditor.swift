import SwiftUI

/// Presentation-only edit for existing definitions, including advanced templates.
/// There are deliberately no recurrence, assignee, points or approval controls here.
struct TaskIconMetadataEditor: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var homes: HomeService
    @Environment(\.dismiss) private var dismiss
    let homeID: UUID
    let recordID: UUID
    let engine: TaskIconEngine
    let title: String
    let originalKey: String?
    @State private var key: String?
    @State private var loaded = false
    @State private var saving = false
    @State private var message: String?
    var body: some View {
        NavigationStack {
            Form {
                Text(title).font(.headline).fixedSize(horizontal: false, vertical: true)
                TaskIconTile(key: key, size: 72)
                TaskIconField(selection: $key)
                if let message { Text(message).foregroundStyle(HomeyTheme.danger) }
            }
            .scrollContentBackground(.hidden).background(HomeyTheme.backgroundPrimary)
            .navigationTitle("Task Icon").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { Task { await save() } }.disabled(saving || !TaskIconActivation.hostedContractsVerified || key == originalKey) }
            }
            .disabled(saving).interactiveDismissDisabled(saving)
            .onAppear { if !loaded { key = originalKey; loaded = true } }
            .onChange(of: homes.recipeSaveGeneration) { _, _ in dismiss() }
            .onChange(of: authentication.recipeSaveGeneration) { _, _ in dismiss() }
        }
    }
    private func save() async {
        guard !saving, homes.selectedHomeID == homeID,
              let user = authentication.currentUser?.id,
              [.owner, .admin].contains(homes.selectedHomeRole(currentUserID: user) ?? .member) else { return }
        let generation = homes.recipeSaveGeneration
        saving = true; defer { saving = false }
        do {
            try await TaskIconPersistence.set(homeID: homeID, recordID: recordID, engine: engine, key: key)
            guard homes.recipeSaveGeneration == generation, authentication.currentUser?.id == user else { return }
            NotificationCenter.default.post(name: .homeyChoresDidChange, object: nil)
            dismiss()
        } catch { message = "Couldn't confirm the icon change. Close and refresh before trying again." }
    }
}
