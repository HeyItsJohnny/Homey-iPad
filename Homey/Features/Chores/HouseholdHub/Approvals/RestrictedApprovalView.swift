import SwiftUI

@MainActor struct RestrictedApprovalView: View {
    let context: RestrictedApprovalContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var parent: HomeAdminAccessController
    @StateObject private var model: RestrictedApprovalModel
    init(context: RestrictedApprovalContext, refreshBoard: @escaping (RestrictedApprovalContext) async -> Void = { _ in }) {
        self.context = context
        _parent = StateObject(wrappedValue: HomeAdminAccessController(service: RestrictedHubParentPINService(context: context)))
        _model = StateObject(wrappedValue: RestrictedApprovalModel(service: SupabaseRestrictedApprovalService(), refreshBoard: refreshBoard))
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch parent.state {
                    case .locked, .verifying:
                        HomeAdminPINEntryView(homeID: context.homeID, controller: parent, title: "Parent Approvals", forceVertical: true)
                    case .unlocked:
                        if !RestrictedApprovalActivation.available {
                            Text(RestrictedApprovalError.unavailable.localizedDescription)
                        } else {
                            queue
                        }
                    }
                }.padding(24).frame(maxWidth: 1000, alignment: .leading).frame(maxWidth: .infinity)
            }
            .background(HomeyTheme.backgroundPrimary)
            .navigationTitle("Pending Approvals").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { close(); dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if case .unlocked = parent.state { Button("Lock", systemImage: "lock.fill") { close() } }
                }
            }
            .refreshable { if case .unlocked = parent.state { await model.refresh() } }
            .task(id: context) {
                close(); parent.scope(to: context.homeID)
                parent.scopeRequester("\(context.principal.userID).\(context.principal.sessionID)")
            }
            .onChange(of: parent.state) { _, state in
                switch state {
                case .unlocked(let session):
                    let generation = parent.authorizationGeneration
                    Task { await model.configure(context: context, session: session, parent: parent, generation: generation) }
                default: model.invalidate()
                }
            }
            .onChange(of: scenePhase) { _, phase in if phase != .active { close() } }
            .onDisappear { close() }
        }
        .privacySensitive()
    }
    private var queue: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Review submitted work").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("Points are awarded by Homey only after approval. Request Redo returns work to the assigned child.")
                .foregroundStyle(HomeyTheme.textSecondary)
            if model.isLoading || (!model.hasLoaded && model.message == nil) { ProgressView("Loading approvals…") }
            if let message = model.message { Text(message).foregroundStyle(HomeyTheme.danger).fixedSize(horizontal: false, vertical: true) }
            if model.hasLoaded && !model.isLoading && model.rows.isEmpty && model.message == nil {
                Label("No submissions awaiting approval", systemImage: "checkmark.circle").foregroundStyle(HomeyTheme.textSecondary)
            }
            ForEach(model.rows) { row in card(row) }
            if model.canLoadMore { Button("Load More") { Task { await model.loadMore() } }.buttonStyle(.bordered).frame(minHeight: 44) }
            if model.limitReached { Text(RestrictedApprovalError.limitReached.localizedDescription).font(.footnote) }
            Button("Refresh Approvals") { Task { await model.refresh() } }.buttonStyle(.bordered).disabled(model.isLoading)
        }
    }
    private func card(_ row: RestrictedPendingApproval) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(row.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            Label(row.assignee_display_name, systemImage: "person.fill").font(.subheadline)
            if row.item_type == .chore { Text("House Chore").font(.caption).foregroundStyle(HomeyTheme.textSecondary) }
            if let date = try? HouseholdHubDate.timestamp(row.submitted_at) {
                Text("Submitted \(formatted(date))").font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
            }
            Label("Awaiting Approval", systemImage: "clock").foregroundStyle(HomeyTheme.textSecondary)
            Text("\(row.points) points after approval").font(.subheadline)
            if row.requires_photo { Label(RestrictedApprovalError.photoUnavailable.localizedDescription, systemImage: "camera.fill").foregroundStyle(HomeyTheme.warning) }
            if model.processing.contains(row.id) { ProgressView("Reviewing…") }
            VStack(spacing: 10) {
                Button("Approve") { Task { await model.review(row.id, decision: .approved) } }
                    .buttonStyle(HomeyPrimaryButtonStyle()).accessibilityLabel("Approve \(row.title) for \(row.assignee_display_name)")
                Button("Request Redo") { Task { await model.review(row.id, decision: .needsRedo) } }
                    .buttonStyle(.bordered).tint(HomeyTheme.primary).frame(minHeight: 44)
                    .accessibilityLabel("Request redo of \(row.title) for \(row.assignee_display_name)")
            }
            .disabled(row.requires_photo || model.processing.contains(row.id) || model.uncertain.contains(row.id) ||
                      !RestrictedApprovalActivation.reviewEnabled)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(HomeyTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.card))
        .overlay { RoundedRectangle(cornerRadius: HomeyRadius.card).stroke(HomeyTheme.borderSubtle) }
    }
    private func formatted(_ date: Date) -> String {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        f.timeZone = TimeZone(identifier: model.timezone); return f.string(from: date)
    }
    private func close() { model.invalidate(); parent.lock() }
}
