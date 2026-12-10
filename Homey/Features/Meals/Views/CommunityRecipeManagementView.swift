import SwiftUI

/// Shared lifecycle for the existing Explore and View All surfaces. No second
/// account store or navigation destination is introduced.
struct CommunityDiscoveryLifecycle: ViewModifier {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var homes: HomeService
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var viewModel: GlobalMealsExploreViewModel
    let homeID: UUID?
    let mealType: MealType?

    private var scopeKey: String {
                return "\(authentication.currentUser?.id.uuidString ?? "none"):\(authentication.recipeSaveGeneration):\(homes.recipeSaveGeneration):\(homeID?.uuidString ?? "none"):\(mealType?.rawValue ?? "all")"
    }
    private var context: RecipeSaveContext? {
        guard CommunityVisibilityRouting.isEnabled, let homeID else { return nil }
        return try? RecipeSaveContext(authentication: authentication, homes: homes, homeID: homeID)
    }
    func body(content: Content) -> some View {
        content
            .task(id: scopeKey) {
                 viewModel.configureVisibility(context: context)
                viewModel.configure(homeId: homeID, selectedMealType: mealType)
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active, CommunityVisibilityRouting.isEnabled else { return }
                viewModel.configureVisibility(context: context)
                viewModel.configure(homeId: homeID, selectedMealType: mealType)
                viewModel.reload()
            }
            .onReceive(NotificationCenter.default.publisher(for: CommunityVisibilityRouting.changed)) { event in
                visibilityChanged(event)
            }
            .onReceive(NotificationCenter.default.publisher(for: CommunityVisibilityRouting.invalidated)) { event in
                visibilityChanged(event)
            }
            .onReceive(NotificationCenter.default.publisher(for: .homeyMealsDidChange)) { _ in
                if CommunityVisibilityRouting.isEnabled { viewModel.communityVisibilityDidChange() }
            }
            .onDisappear { viewModel.invalidateVisibilityScope() }
    }
    private func visibilityChanged(_ event: Notification) {
        guard CommunityVisibilityRouting.isEnabled,
              event.userInfo?["userID"] as? UUID == authentication.currentUser?.id else { return }
        viewModel.communityVisibilityDidChange(id: event.userInfo?["recipeID"] as? UUID,
            visible: event.userInfo?["visible"] as? Bool)
    }
}

/// Only creator management metadata is rendered. Hidden recipes never open a
/// public content reader here, and the bounded response is not presented as exhaustive.
struct CommunityRecipeManagementView: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var homes: HomeService
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = CommunityRecipeVisibilityModel()
    @State private var expanded = false

    private var context: RecipeSaveContext? {
        guard CommunityVisibilityRouting.isEnabled, let homeID = homes.selectedHomeID else { return nil }
        return try? RecipeSaveContext(authentication: authentication, homes: homes, homeID: homeID)
    }
    private var scopeKey: String {
        "\(authentication.currentUser?.id.uuidString ?? "none"):\(authentication.recipeSaveGeneration):\(homes.recipeSaveGeneration)"
    }
    var body: some View {
        if CommunityVisibilityRouting.isEnabled {
            DisclosureGroup("My Community recipes", isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Up to 100 of your contributions are shown. This list may not include all of your recipes.")
                        .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                    if model.matches(context) {
                        if model.isLoading { ProgressView("Refreshing your recipes…") }
                        if let message = model.feedback { Text(message).font(.subheadline).accessibilityIdentifier("community-management-feedback") }
                        if let message = model.errorMessage { Text(message).font(.subheadline).foregroundStyle(HomeyTheme.danger) }
                        ForEach(model.items, id: \.globalRecipeID) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(item.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                                Text("\(item.status.capitalized) · \(item.displayOnCommunity ? "Shown on Community" : "Hidden from Community")")
                                    .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                                if item.status == "active" && !item.displayOnCommunity {
                                    Button {
                                        let expectedScope = context?.scope
                                        Task { if let expectedScope { await model.show(item, expectedScope: expectedScope) } }
                                    } label: {
                                        Label("Show on Community", systemImage: "eye").frame(minHeight: 44)
                                    }
                                    .disabled(!model.canShow(item))
                                    .accessibilityLabel("Show \(item.title) on Community")
                                } else if item.status != "active" {
                                    Text("Only active recipes can be shown on Community.")
                                        .font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                                }
                                if model.busyID == item.globalRecipeID { ProgressView("Updating visibility…") }
                            }
                            .padding(.vertical, 8)
                        }
                        if model.hasLoaded && model.items.isEmpty && !model.isLoading {
                            Text("No Community recipe metadata was returned.").font(.subheadline)
                        }
                        Button("Refresh my recipes", systemImage: "arrow.clockwise") { Task { await model.load() } }
                            .frame(minHeight: 44).disabled(model.isLoading || model.busyID != nil)
                    } else {
                        Text("Your recipes are unavailable. Check your Home and account, then reopen this section.")
                            .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                .padding(.top, 12)
            }
            .font(.headline)
            .tint(HomeyTheme.primary)
            .padding(20)
            .dashboardCard(cornerRadius: HomeyRadius.card)
            .task(id: "\(scopeKey):\(expanded)") {
                guard !Task.isCancelled else { return }
                model.configure(context: context)
                if expanded && scenePhase == .active { await model.load() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && expanded { Task { await model.load() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: CommunityVisibilityRouting.changed)) { event in refresh(event) }
            .onReceive(NotificationCenter.default.publisher(for: CommunityVisibilityRouting.invalidated)) { event in refresh(event) }
            .onReceive(NotificationCenter.default.publisher(for: .homeyMealsDidChange)) { _ in
                if expanded && scenePhase == .active { Task { await model.load() } }
            }
            .onDisappear { model.invalidate() }
        }
    }
    private func refresh(_ event: Notification) {
        guard expanded, scenePhase == .active, event.userInfo?["userID"] as? UUID == authentication.currentUser?.id else { return }
        Task { await model.load() }
    }
}
