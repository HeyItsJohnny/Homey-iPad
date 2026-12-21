import SwiftUI

/// Uses the existing separate Daily Task engine and permanent Family Member assignees.
struct DailyTaskEditorView: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var homes: HomeService
    @Environment(\.dismiss) private var dismiss
    let homeID: UUID
    let original: DailyTaskSaveParameters?
    let originalIcon: String?
    @State private var name = ""
    @State private var points = 0
    @State private var people: Set<UUID> = []
    @State private var key: String?
    @State private var loaded = false
    @State private var saving = false
    @State private var message: String?
    @State private var attempt: DailyTaskSaveParameters?
    @State private var attemptKey: String?
    @State private var iconOnlyAttempt: Bool?
    @State private var uncertainCreation = false
    var body: some View {
        NavigationStack {
            Form {
                TextField("Task Name", text: $name)
                Stepper("\(points) points", value: $points, in: 0...10000)
                TaskIconField(selection: $key)
                Section("Family Members") {
                    ForEach(homes.assignmentMembersForSelectedHome()) { member in
                        Button { if people.contains(member.userId) { people.remove(member.userId) } else { people.insert(member.userId) } } label: {
                            Label(member.displayName, systemImage: people.contains(member.userId) ? "checkmark.circle.fill" : "circle")
                        }.accessibilityAddTraits(people.contains(member.userId) ? .isSelected : [])
                    }
                }
                if let message { Text(message).foregroundStyle(HomeyTheme.danger) }
            }
            .scrollContentBackground(.hidden).background(HomeyTheme.backgroundPrimary)
            .navigationTitle(original == nil ? "Add Daily Task" : "Edit Daily Task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { Task { await save() } }.disabled(saving || uncertainCreation || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || people.isEmpty) }
            }
            .disabled(saving).interactiveDismissDisabled(saving)
            .task {
                guard !loaded else { return }; loaded = true
                name = original?.name ?? ""; points = original?.points ?? 0
                people = Set(original?.assigneeIDs ?? []); key = originalIcon
                if let user = authentication.currentUser { await homes.loadAssignmentMembers(for: homeID, currentUser: user) }
            }
            .onChange(of: homes.recipeSaveGeneration) { _, _ in dismiss() }
            .onChange(of: authentication.recipeSaveGeneration) { _, _ in dismiss() }
        }
    }
    private func save() async {
        guard !saving, homes.selectedHomeID == homeID, let actor = authentication.currentUser?.id,
              [.owner, .admin].contains(homes.selectedHomeRole(currentUserID: actor) ?? .member) else { return }
        let generation = homes.recipeSaveGeneration
        let parameters = DailyTaskSaveParameters(homeID: homeID, taskID: original?.taskID, name: name.trimmingCharacters(in: .whitespacesAndNewlines), points: points, assigneeIDs: people.sorted { $0.uuidString < $1.uuidString })
        if let attempt, parameters != attempt || key != attemptKey { message = "Retry the original save or close and refresh before making changes."; return }
        saving = true; message = nil; defer { saving = false }
        do {
            if attempt == nil {
                iconOnlyAttempt = original?.taskID != nil && parameters == original && key != originalIcon
                attempt = parameters; attemptKey = key
            }
            if iconOnlyAttempt == true, let id = original?.taskID {
                try await TaskIconPersistence.set(homeID: homeID, recordID: id, engine: .daily, key: key)
            } else {
                _ = try await DailyTaskService().save(parameters, iconKey: key)
            }
            guard homes.recipeSaveGeneration == generation, authentication.currentUser?.id == actor else { return }
            NotificationCenter.default.post(name: .homeyChoresDidChange, object: nil)
            dismiss()
        } catch {
            if original == nil && attempt != nil {
                uncertainCreation = true
                message = "Creation could not be confirmed. Close and refresh Daily Tasks before creating another."
            } else { message = "Couldn't confirm the save. Retry unchanged, or close and refresh Daily Tasks." }
        }
    }
}
