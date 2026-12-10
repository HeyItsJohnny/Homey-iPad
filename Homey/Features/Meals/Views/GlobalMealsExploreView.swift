import SwiftUI

struct GlobalMealsExploreView: View {
    @EnvironmentObject private var authenticationService: AuthenticationService
    @EnvironmentObject private var homeService: HomeService
    @ObservedObject var viewModel: GlobalMealsExploreViewModel
    let selectedHomeID: UUID?
    let selectedMealType: MealType?
    @Binding var isFiltersPresented: Bool
    let onOpenHomeMeal: (UUID) -> Void
    let onHomeMealAdded: (UUID) -> Void
    let onViewAllTrending: () -> Void

    @State private var browseLayout: GlobalMealsBrowseLayout = .grid
    @State private var selectedDetailMeal: GlobalMeal?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            CommunityRecipeManagementView()
            if !viewModel.isVisibilityScopeCurrent {
                Text("Community recipes are unavailable. Check your Home and account.")
                    .foregroundStyle(HomeyTheme.textSecondary)
            } else {
            if let successMessage = viewModel.successMessage {
                GlobalMealStatusBanner(message: successMessage, homeMealId: viewModel.addedHomeMealId, onOpenHomeMeal: onOpenHomeMeal)
            }

            if let errorMessage = viewModel.errorMessage, viewModel.meals.isEmpty, viewModel.trendingMeals.isEmpty {
                GlobalMealMessageCard(
                    title: "Community Recipes",
                    message: errorMessage,
                    systemImage: "exclamationmark.triangle.fill",
                    buttonTitle: "Retry"
                ) {
                    viewModel.reload()
                }
            } else {
                exploreContent
            }
            }
        }
        .modifier(CommunityDiscoveryLifecycle(viewModel: viewModel, homeID: selectedHomeID, mealType: selectedMealType))
        .sheet(item: $selectedDetailMeal) { meal in
            GlobalMealDetailView(
                meal: meal,
                viewModel: viewModel,
                addState: viewModel.addStates[meal.id] ?? .available,
                onOpenHomeMeal: onOpenHomeMeal,
                onHomeMealAdded: onHomeMealAdded
            )
        }
        .sheet(isPresented: $isFiltersPresented) {
            GlobalMealsFiltersView(filters: $viewModel.filters)
        }
    }

    private var exploreContent: some View {
        VStack(alignment: .leading, spacing: 24) {
            heroContainer
            browseContainer
        }
    }

    private var visibleRecipeCount: Int {
        max(viewModel.meals.count, viewModel.trendingMeals.count)
    }

    private var heroContainer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) {
                CommunityRecipesIntroCard(
                    recipeCount: visibleRecipeCount
                )
                    .frame(width: 300)
                    .fixedSize(horizontal: false, vertical: true)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)

                trendingSection
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .top, spacing: 16) {
                CommunityRecipesIntroCard(
                    recipeCount: visibleRecipeCount
                )
                    .frame(width: 280)
                    .fixedSize(horizontal: false, vertical: true)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)

                trendingSection
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "Trending Now",
                subtitle: "Popular recipes this week in Homey homes.",
                actionTitle: viewModel.trendingMeals.isEmpty ? nil : "View All >"
            ) {
                onViewAllTrending()
            }

            if viewModel.isLoadingInitial && viewModel.trendingMeals.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 16) {
                        ForEach(0..<4, id: \.self) { _ in
                            GlobalMealSkeletonCard(width: 232, imageHeight: 126)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            } else if viewModel.trendingMeals.isEmpty {
                GlobalMealMessageCard(title: "Community recipes are coming soon.", message: "Check back for shared recipes from Homey homes.", systemImage: "sparkles")
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 16) {
                        ForEach(viewModel.trendingMeals) { meal in
                            GlobalMealCard(
                                meal: meal,
                                style: .compact,
                                addState: viewModel.addStates[meal.id] ?? .available,
                                onSelect: { selectedDetailMeal = meal },
                                onAdd: { addToHome(meal) },
                                onOpenHomeMeal: onOpenHomeMeal
                            )
                            .frame(width: 232)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var browseContainer: some View {
        VStack(alignment: .leading, spacing: 18) {
            browseHeader

            if viewModel.isLoadingInitial && viewModel.meals.isEmpty {
                LazyVGrid(columns: gridColumns, spacing: 16) {
                    ForEach(0..<6, id: \.self) { _ in
                        GlobalMealSkeletonCard(width: nil, imageHeight: 136)
                    }
                }
            } else if viewModel.meals.isEmpty {
                GlobalMealMessageCard(
                    title: viewModel.searchText.isEmpty && !viewModel.filters.hasActiveFilters ? "Community recipes are coming soon." : "No recipes matched your filters.",
                    message: viewModel.searchText.isEmpty && !viewModel.filters.hasActiveFilters ? "Shared recipes will appear here when they are available." : "Try a different search or filter combination.",
                    systemImage: "fork.knife"
                )
            } else {
                switch browseLayout {
                case .grid:
                    LazyVGrid(columns: gridColumns, spacing: 16) {
                        ForEach(viewModel.meals) { meal in
                            GlobalMealCard(
                                meal: meal,
                                style: .standard,
                                addState: viewModel.addStates[meal.id] ?? .available,
                                onSelect: { selectedDetailMeal = meal },
                                onAdd: { addToHome(meal) },
                                onOpenHomeMeal: onOpenHomeMeal
                            )
                            .onAppear {
                                viewModel.loadNextPageIfNeeded(currentMeal: meal)
                            }
                        }
                    }
                case .list:
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.meals) { meal in
                            GlobalMealListRow(
                                meal: meal,
                                addState: viewModel.addStates[meal.id] ?? .available,
                                onSelect: { selectedDetailMeal = meal },
                                onAdd: { addToHome(meal) },
                                onOpenHomeMeal: onOpenHomeMeal
                            )
                            .onAppear {
                                viewModel.loadNextPageIfNeeded(currentMeal: meal)
                            }
                        }
                    }
                }

                if viewModel.isLoadingMore {
                    HStack {
                        Spacer()
                        ProgressView()
                            .tint(HomeyTheme.primary)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            }

            featureStrip
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }

    private var browseHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 14) {
                browseTitle
                Spacer()
                browseControls
            }

            VStack(alignment: .leading, spacing: 12) {
                browseTitle
                browseControls
            }
        }
    }

    private var browseTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Browse All Recipes")
                .font(.title3.weight(.bold))
                .foregroundStyle(HomeyTheme.textPrimary)
            Text("Community recipes you can save to this Home.")
                .font(.subheadline)
                .foregroundStyle(HomeyTheme.textSecondary)
        }
    }

    private var browseControls: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(GlobalMealsSort.allCases) { sort in
                    Button {
                        viewModel.filters.sort = sort
                    } label: {
                        if viewModel.filters.sort == sort {
                            Label(sort.title, systemImage: "checkmark")
                        } else {
                            Text(sort.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("Sort by: \(viewModel.filters.sort.title)")
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(HomeyTheme.surfacePrimary, in: Capsule())
                .overlay { Capsule().stroke(HomeyTheme.borderSubtle, lineWidth: 1) }
            }
            .buttonStyle(.plain)

            GlobalMealsBrowseLayoutToggle(selection: $browseLayout)
        }
    }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 230), spacing: 16)]
    }

    private var featureStrip: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
            GlobalMealInfoCard(title: "Add to Your Home", message: "Save any recipe to your Home with one tap.", systemImage: "plus.circle.fill")
            GlobalMealInfoCard(title: "Make It Your Own", message: "Customize ingredients, notes, photos, and cooking details.", systemImage: "slider.horizontal.3")
            GlobalMealInfoCard(title: "Plan & Cook", message: "Use saved recipes with your Meal Planner and Calendar.", systemImage: "calendar.badge.checkmark")
            GlobalMealInfoCard(title: "Share Your Favorites", message: "Sharing recipes with other Homey homes is coming later.", systemImage: "square.and.arrow.up")
        }
        .padding(.top, 4)
    }

    private func sectionHeader(title: String, subtitle: String, actionTitle: String?, action: @escaping () -> Void) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(HomeyTheme.textPrimary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(HomeyTheme.textSecondary)
            }

            Spacer()

            if let actionTitle {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HomeyTheme.primary)
                    .buttonStyle(.plain)
            }
        }
    }

    private var modernCopyContext: RecipeSaveContext? {
        guard let homeID = homeService.selectedHomeID else { return nil }
        return try? RecipeSaveContext(authentication: authenticationService, homes: homeService, homeID: homeID)
    }

    private func addToHome(_ meal: GlobalMeal) {
        let context = modernCopyContext
        Task {
            guard let result = await viewModel.addToHome(meal, context: context) else { return }
            onHomeMealAdded(result.homeMealId)
        }
    }
}

private struct GlobalMealsExploreLoadKey: Hashable {
    let homeId: UUID?
    let selectedMealType: MealType?
}

struct GlobalRecipesLibraryView: View {
    @EnvironmentObject private var authenticationService: AuthenticationService
    @EnvironmentObject private var homeService: HomeService
    let launchContext: GlobalRecipesLibraryLaunchContext
    let selectedHomeID: UUID?
    let onOpenHomeMeal: (UUID) -> Void
    let onHomeMealAdded: (UUID) -> Void

    @StateObject private var viewModel = GlobalMealsExploreViewModel()
    @State private var selectedMealType: MealType?
    @State private var selectedDetailMeal: GlobalMeal?
    @State private var isFiltersPresented = false
    @State private var browseLayout: GlobalMealsBrowseLayout = .grid

    var body: some View {
        ZStack {
            HomeyTheme.backgroundPrimary
                .ignoresSafeArea()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    header
                    searchBar
                    controls
                    CommunityRecipeManagementView()
                    if viewModel.isVisibilityScopeCurrent {
                        recipeContent
                    } else {
                        Text("Community recipes are unavailable. Check your Home and account.")
                            .foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                .padding(.horizontal, 34)
                .padding(.top, 34)
                .padding(.bottom, 38)
                .frame(maxWidth: 1180, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Community Recipes")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(CommunityDiscoveryLifecycle(viewModel: viewModel, homeID: selectedHomeID, mealType: selectedMealType))
        .sheet(item: $selectedDetailMeal) { meal in
            GlobalMealDetailView(
                meal: meal,
                viewModel: viewModel,
                addState: viewModel.addStates[meal.id] ?? .available,
                onOpenHomeMeal: onOpenHomeMeal,
                onHomeMealAdded: onHomeMealAdded
            )
        }
        .sheet(isPresented: $isFiltersPresented) {
            GlobalMealsFiltersView(filters: $viewModel.filters)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Community Recipes")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(HomeyTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text("Discover recipes shared across Homey.")
                .font(.title3)
                .foregroundStyle(HomeyTheme.textSecondary)
        }
    }

    private var searchBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                searchField
                filterButton
                GlobalMealsBrowseLayoutToggle(selection: $browseLayout)
            }

            VStack(alignment: .leading, spacing: 10) {
                searchField
                HStack(spacing: 10) {
                    filterButton
                    GlobalMealsBrowseLayoutToggle(selection: $browseLayout)
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(HomeyTheme.textSecondary)
                .accessibilityHidden(true)

            TextField("Search community recipes...", text: $viewModel.searchText)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(HomeyTheme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .font(.body.weight(.medium))
        .foregroundStyle(HomeyTheme.textPrimary)
        .padding(.horizontal, 18)
        .frame(minHeight: 56)
        .background(HomeyTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous)
                .stroke(HomeyTheme.borderSubtle, lineWidth: 1)
        }
    }

    private var controls: some View {
        mealTypeChips
    }

    private var mealTypeChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 18) {
                RecipeLibraryCategoryTab(title: "All", isSelected: selectedMealType == nil) {
                    selectedMealType = nil
                }

                ForEach(MealType.allCases) { mealType in
                    RecipeLibraryCategoryTab(title: mealType.displayName, isSelected: selectedMealType == mealType) {
                        selectedMealType = mealType
                    }
                }

                sortMenu
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var filterButton: some View {
        Button {
            isFiltersPresented = true
        } label: {
            Label("Filters", systemImage: "line.3.horizontal.decrease.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 42)
                .background(HomeyTheme.surfacePrimary, in: Capsule())
                .overlay { Capsule().stroke(HomeyTheme.borderSubtle, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filter community recipes")
    }

    private var sortMenu: some View {
        Menu {
            ForEach(GlobalMealsSort.allCases) { sort in
                Button {
                    viewModel.filters.sort = sort
                } label: {
                    if viewModel.filters.sort == sort {
                        Label(sort.title, systemImage: "checkmark")
                    } else {
                        Text(sort.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("Sort: \(viewModel.filters.sort.title)")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(HomeyTheme.textPrimary)
            .padding(.horizontal, 14)
            .frame(minHeight: 42)
            .background(HomeyTheme.surfacePrimary, in: Capsule())
            .overlay { Capsule().stroke(HomeyTheme.borderSubtle, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sort community recipes")
    }

    @ViewBuilder
    private var recipeContent: some View {
        if viewModel.isLoadingInitial && viewModel.meals.isEmpty {
            LazyVGrid(columns: gridColumns, spacing: 16) {
                ForEach(0..<8, id: \.self) { _ in
                    GlobalMealSkeletonCard(width: nil, imageHeight: 136)
                }
            }
        } else if let errorMessage = viewModel.errorMessage, viewModel.meals.isEmpty {
            GlobalMealMessageCard(
                title: "Homey couldn't load Community Recipes.",
                message: errorMessage.isEmpty ? "Please try again." : "Please try again.",
                systemImage: "exclamationmark.triangle.fill",
                buttonTitle: "Retry"
            ) {
                viewModel.reload()
            }
        } else if viewModel.meals.isEmpty {
            GlobalMealMessageCard(
                title: hasActiveQuery ? "No recipes matched your search and filters." : "Community recipes are coming soon.",
                message: hasActiveQuery ? "Clear filters or try a different search." : "Shared recipes will appear here when they are available.",
                systemImage: "fork.knife",
                buttonTitle: hasActiveQuery ? "Clear Filters" : nil
            ) {
                clearFilters()
            }
        } else {
            switch browseLayout {
            case .grid:
                LazyVGrid(columns: gridColumns, spacing: 16) {
                    ForEach(viewModel.meals) { meal in
                        GlobalMealCard(
                            meal: meal,
                            style: .standard,
                            addState: viewModel.addStates[meal.id] ?? .available,
                            onSelect: { openGlobalRecipe(meal) },
                            onAdd: { addToHome(meal) },
                            onOpenHomeMeal: onOpenHomeMeal
                        )
                        .onAppear {
                            viewModel.loadNextPageIfNeeded(currentMeal: meal)
                        }
                    }
                }
            case .list:
                LazyVStack(spacing: 12) {
                    ForEach(viewModel.meals) { meal in
                        GlobalMealListRow(
                            meal: meal,
                            addState: viewModel.addStates[meal.id] ?? .available,
                            onSelect: { openGlobalRecipe(meal) },
                            onAdd: { addToHome(meal) },
                            onOpenHomeMeal: onOpenHomeMeal
                        )
                        .onAppear {
                            viewModel.loadNextPageIfNeeded(currentMeal: meal)
                        }
                    }
                }
            }

            if viewModel.isLoadingMore {
                HStack {
                    Spacer()
                    ProgressView()
                        .tint(HomeyTheme.primary)
                    Spacer()
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 230), spacing: 16)]
    }

    private var hasActiveQuery: Bool {
        !viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedMealType != nil
            || viewModel.filters.cuisine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            || viewModel.filters.maximumTotalTimeMinutes != nil
            || viewModel.filters.sourceType != nil
    }

    private func clearFilters() {
        viewModel.searchText = ""
        selectedMealType = nil
        viewModel.filters = GlobalMealsFilters()
    }

    private func openGlobalRecipe(_ meal: GlobalMeal) {
        selectedDetailMeal = meal
    }

    private var modernCopyContext: RecipeSaveContext? {
        guard let homeID = homeService.selectedHomeID else { return nil }
        return try? RecipeSaveContext(authentication: authenticationService, homes: homeService, homeID: homeID)
    }

    private func addToHome(_ meal: GlobalMeal) {
        let context = modernCopyContext
        Task {
            guard let result = await viewModel.addToHome(meal, context: context) else { return }
            onHomeMealAdded(result.homeMealId)
        }
    }
}

extension GlobalRecipesLibraryLaunchContext {
    var debugName: String {
        switch self {
        case .trending:
            return "trending"
        }
    }
}

private enum GlobalMealsBrowseLayout: String, CaseIterable, Identifiable {
    case grid
    case list

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .grid:
            return "square.grid.2x2"
        case .list:
            return "list.bullet"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .grid:
            return "Grid view"
        case .list:
            return "List view"
        }
    }
}

private struct GlobalMealsBrowseLayoutToggle: View {
    @Binding var selection: GlobalMealsBrowseLayout

    var body: some View {
        HStack(spacing: 4) {
            ForEach(GlobalMealsBrowseLayout.allCases) { layout in
                Button {
                    selection = layout
                } label: {
                    Image(systemName: layout.systemImage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(selection == layout ? HomeyTheme.primary : HomeyTheme.textSecondary)
                        .frame(width: 36, height: 34)
                        .background(selection == layout ? HomeyTheme.primarySoft : .clear, in: RoundedRectangle(cornerRadius: HomeyRadius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(layout.accessibilityLabel)
            }
        }
        .padding(3)
        .background(HomeyTheme.surfacePrimary, in: Capsule())
        .overlay { Capsule().stroke(HomeyTheme.borderSubtle, lineWidth: 1) }
    }
}

private struct GlobalMealCard: View {
    enum Style {
        case compact
        case standard
    }

    let meal: GlobalMeal
    let style: Style
    let addState: GlobalMealAddState
    let onSelect: () -> Void
    let onAdd: () -> Void
    let onOpenHomeMeal: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topLeading) {
                GlobalMealPhotoView(path: meal.primaryPhotoPath)
                    .frame(height: style == .compact ? 126 : 150)
                    .clipShape(RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous))

                if meal.isRecentlyPublished {
                    Text("New")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(HomeyTheme.success, in: Capsule())
                        .padding(10)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(meal.name)
                    .font(style == .compact ? .subheadline.weight(.bold) : .headline.weight(.bold))
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    if style == .standard, meal.saveCount > 0 {
                        Label("\(meal.saveCount) saves", systemImage: "bookmark.fill")
                            .foregroundStyle(HomeyTheme.peach)
                    }

                    if let timeText = primaryTimeText {
                        Label(timeText, systemImage: "clock")
                            .foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                .font(.caption.weight(.semibold))

                if let cuisine = meal.cuisine, !cuisine.isEmpty {
                    Text(cuisine)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(HomeyTheme.textSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    ForEach(Array(meal.mealTypeValues.prefix(style == .compact ? 1 : 2)), id: \.self) { type in
                        Text(type.displayName)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(HomeyTheme.primary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(HomeyTheme.primarySoft, in: Capsule())
                    }
                }
            }

            addButton
        }
        .padding(14)
        .dashboardCard(cornerRadius: HomeyRadius.page)
        .contentShape(RoundedRectangle(cornerRadius: HomeyRadius.page, style: .continuous))
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens community recipe details")
    }

    @ViewBuilder
    private var addButton: some View {
        switch addState {
        case .available:
            Button(action: onAdd) {
                Label("Add to Home", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(HomeyTheme.primary)
            .accessibilityLabel("Add \(meal.name) to Home")
        case .adding:
            Button {} label: {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                    Text("Adding")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(HomeyPrimaryButtonStyle())
            .controlSize(.small)
            .disabled(true)
        case .added(let homeMealId):
            Button {
                onOpenHomeMeal(homeMealId)
            } label: {
                Label("In Your Recipes", systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(HomeyTheme.success)
            .accessibilityLabel("Open \(meal.name) in Your Recipes")
        }
    }

    private var accessibilityLabel: String {
        var parts = [meal.name]
        if let cuisine = meal.cuisine { parts.append(cuisine) }
        if let timeText = primaryTimeText { parts.append(timeText) }
        if meal.saveCount > 0 { parts.append("\(meal.saveCount) saves") }
        return parts.joined(separator: ", ")
    }

    private var primaryTimeText: String? {
        if style == .compact, let prepTime = meal.prepTimeMinutes {
            return "Prep \(prepTime) min"
        }
        if let totalTime = meal.resolvedTotalTimeMinutes {
            return "\(totalTime) min"
        }
        return nil
    }
}

private struct GlobalMealListRow: View {
    let meal: GlobalMeal
    let addState: GlobalMealAddState
    let onSelect: () -> Void
    let onAdd: () -> Void
    let onOpenHomeMeal: (UUID) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            GlobalMealPhotoView(path: meal.primaryPhotoPath)
                .frame(width: 96, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))

            VStack(alignment: .leading, spacing: 7) {
                Text(meal.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    ForEach(Array(meal.mealTypeValues.prefix(2)), id: \.self) { type in
                        Text(type.displayName)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(HomeyTheme.primary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(HomeyTheme.primarySoft, in: Capsule())
                    }
                    if let cuisine = meal.cuisine, !cuisine.isEmpty {
                        Text(cuisine)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(HomeyTheme.textSecondary)
                    }
                    if let totalTime = meal.resolvedTotalTimeMinutes {
                        Label("\(totalTime) min", systemImage: "clock")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(HomeyTheme.textSecondary)
                    }
                }

                HStack(spacing: 10) {
                    if meal.saveCount > 0 {
                        Label("\(meal.saveCount) saves", systemImage: "bookmark.fill")
                            .foregroundStyle(HomeyTheme.peach)
                    }
                    if let sourceName = meal.sourceName, !sourceName.isEmpty {
                        Text(sourceName)
                            .foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                .font(.caption.weight(.semibold))
            }

            Spacer(minLength: 12)

            listAction
                .frame(width: 150)
        }
        .padding(12)
        .dashboardCard(cornerRadius: HomeyRadius.card)
        .contentShape(RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous))
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(meal.name)
        .accessibilityHint("Opens community recipe details")
    }

    @ViewBuilder
    private var listAction: some View {
        switch addState {
        case .available:
            Button(action: onAdd) {
                Label("Add to Home", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(HomeyTheme.primary)
        case .adding:
            Button {} label: {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(true)
        case .added(let homeMealId):
            Button {
                onOpenHomeMeal(homeMealId)
            } label: {
                Label("Open Recipe", systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(HomeyTheme.success)
        }
    }
}

private struct GlobalMealDetailView: View {
    @EnvironmentObject private var homeService: HomeService
    let meal: GlobalMeal
    @ObservedObject var viewModel: GlobalMealsExploreViewModel
    let addState: GlobalMealAddState
    let onOpenHomeMeal: (UUID) -> Void
    let onHomeMealAdded: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var authenticationService: AuthenticationService
    @State private var isShowingHideConfirmation = false
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var visibility = CommunityRecipeVisibilityModel()
    @StateObject private var access = CommunityRecipeAccess()
    @State private var isDetailActive = false

    var body: some View {
        NavigationStack {
            ZStack {
                HomeyTheme.backgroundPrimary.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {

                            if let message = visibility.feedback, modernContextCurrent { Text(message).font(.subheadline) }
                            if let message = visibility.errorMessage, modernContextCurrent { Text(message).foregroundStyle(HomeyTheme.danger) }
                            if let detail = access.detail, modernContextCurrent {
                                hero
                                detailContent(detail)
                            } else if access.loading && modernContextCurrent {
                                ProgressView("Checking recipe availability…")
                            } else {
                                Text("This Community recipe is unavailable. Existing Home copies are unchanged.")
                                    .font(.body).foregroundStyle(HomeyTheme.textSecondary)
                                Button("Retry", systemImage: "arrow.clockwise") { Task { await refreshModernDetail() } }
                                    .frame(minHeight: 44).disabled(access.loading || visibility.busyID != nil)
                            }

                    }
                    .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 34)
                    .frame(maxWidth: 760).frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Community Recipe").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if canHideCommunityRecipe {
                    ToolbarItem(placement: .primaryAction) {
                        Button(role: nil) {

                                visibility.requestHide(id: displayedMeal.id, creatorID: displayedMeal.createdBy)
                                isShowingHideConfirmation = visibility.pendingHide != nil

                        } label: {
                            if visibility.busyID == meal.id {
                                ProgressView().controlSize(.small)
                            } else {
                                Label("Hide from Community",
                                    systemImage: "eye.slash")
                            }
                        }
                        .disabled(visibility.busyID != nil)
                    }
                }
            }
        }
        .task(id: detailScopeKey) {
            guard !Task.isCancelled else { return }
            isDetailActive = true

            guard CommunityVisibilityRouting.isEnabled else { access.invalidate(); visibility.invalidate(); return }
            visibility.configure(context: modernCopyContext)
            access.invalidate()
            await refreshModernDetail()
            // One task per open detail; no timer publisher or background polling.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                if scenePhase == .active && !isShowingHideConfirmation && visibility.busyID == nil {
                    await refreshModernDetail()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && CommunityVisibilityRouting.isEnabled { Task { await refreshModernDetail() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: CommunityVisibilityRouting.changed)) { event in revalidateVisibility(event) }
        .onReceive(NotificationCenter.default.publisher(for: CommunityVisibilityRouting.invalidated)) { event in revalidateVisibility(event) }
        .onReceive(NotificationCenter.default.publisher(for: .homeyMealsDidChange)) { _ in
            if CommunityVisibilityRouting.isEnabled { access.invalidate(); Task { await refreshModernDetail() } }
        }
        .onDisappear { isDetailActive = false; access.invalidate(); visibility.invalidate(); viewModel.dismissDetail() }
        .confirmationDialog("Hide from Community?", isPresented: Binding(
            get: { isShowingHideConfirmation },
            set: { value in isShowingHideConfirmation = value; if !value { visibility.cancelHide() } }),
            titleVisibility: .visible, presenting: visibility.pendingHide) { confirmation in
            Button("Hide from Community") { Task { await visibility.confirmHide(confirmation) } }
            Button("Cancel", role: .cancel) { visibility.cancelHide() }
        } message: { _ in
            Text("This hides the recipe from public Community discovery. Existing Home copies remain available. You can show an active recipe again from My Community recipes.")
        }

    }

    private var detailScopeKey: String {
                return "\(meal.id):\(authenticationService.currentUser?.id.uuidString ?? "none"):\(authenticationService.recipeSaveGeneration):\(homeService.recipeSaveGeneration)"
    }
    private var modernContextCurrent: Bool { CommunityVisibilityRouting.isEnabled && visibility.matches(modernCopyContext) }
    private func refreshModernDetail() async {
        guard isDetailActive, scenePhase == .active, !isShowingHideConfirmation, visibility.busyID == nil,
              CommunityVisibilityRouting.isEnabled, let context = modernCopyContext, context.isCurrent() else {
            if !modernContextCurrent { access.invalidate() }
            return
        }
        visibility.configure(context: context)
        await access.refresh(id: meal.id, load: { try await viewModel.fetchPublicDetail(id: meal.id) }, validate: context.validate)
    }
    private func revalidateVisibility(_ event: Notification) {
        guard CommunityVisibilityRouting.isEnabled,
              event.userInfo?["userID"] as? UUID == authenticationService.currentUser?.id else { return }
        access.invalidate()
        Task { await refreshModernDetail() }
    }

    private var displayedMeal: GlobalMeal {
         return access.detail?.meal ?? meal
    }

    private var canHideCommunityRecipe: Bool {

            guard modernContextCurrent, let detail = access.detail else { return false }
            return detail.meal.createdBy != nil && detail.meal.createdBy == authenticationService.currentUser?.id

    }

    private var hero: some View {
        let displayedMeal = displayedMeal
        return VStack(alignment: .leading, spacing: 14) {
            GlobalMealPhotoView(path: displayedMeal.primaryPhotoPath)
                .frame(height: 280)
                .clipShape(RoundedRectangle(cornerRadius: HomeyRadius.page, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                Text(displayedMeal.name)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let description = displayedMeal.description, !description.isEmpty {
                    Text(description)
                        .font(.body)
                        .foregroundStyle(HomeyTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                metadataGrid(for: displayedMeal)
                primaryAction
            }
            .padding(20)
        }
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }

    private func detailContent(_ detail: GlobalMealDetail) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if !detail.ingredients.isEmpty {
                GlobalMealDetailSection(title: "Ingredients") {
                    ForEach(detail.ingredients) { ingredient in
                        VStack(alignment: .leading, spacing: 4) {
                            if let section = ingredient.sectionName, !section.isEmpty {
                                Text(section).font(.caption.weight(.medium)).foregroundStyle(HomeyTheme.textSecondary)
                            }
                            Text(ingredient.displayText).font(.body.weight(.regular))
                        }
                            .foregroundStyle(HomeyTheme.textPrimary)
                    }
                }
            }

            if !detail.steps.isEmpty {
                GlobalMealDetailSection(title: "Directions") {
                    ForEach(detail.steps) { step in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(step.sortOrder + 1)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 26, height: 26)
                                .background(HomeyTheme.primary, in: Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                if let section = step.sectionName, !section.isEmpty {
                                    Text(section).font(.caption.weight(.medium)).foregroundStyle(HomeyTheme.textSecondary)
                                }
                                Text(step.stepText)
                                    .font(.subheadline)
                                    .foregroundStyle(HomeyTheme.textPrimary)
                            }
                        }
                    }
                }
            }

            GlobalMealDetailSection(title: "Source") {
                if let sourceURL = meal.sourceURL, let url = URL(string: sourceURL) {
                    Link(meal.sourceName ?? sourceURL, destination: url)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HomeyTheme.primary)
                } else if let sourceName = meal.sourceName {
                    Text(sourceName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HomeyTheme.textPrimary)
                }

                detailRow("Saved", value: "\(meal.saveCount) \(meal.saveCount == 1 ? "Home" : "Homes")", systemImage: "house")
            }

            if let nutrition = meal.nutrition, !nutrition.rows.isEmpty {
                GlobalMealDetailSection(title: "Nutrition") {
                    ForEach(nutrition.rows, id: \.0) { row in
                        detailRow(row.0, value: row.1, systemImage: "leaf")
                    }
                }
            }
        }
    }

    private var modernCopyContext: RecipeSaveContext? {
        guard let homeID = homeService.selectedHomeID else { return nil }
        return try? RecipeSaveContext(authentication: authenticationService, homes: homeService, homeID: homeID)
    }

    private var primaryAction: some View {
        Group {
            switch ((viewModel.addStates[meal.id] ?? .available)) {
            case .available:
                Button {
                    let context = modernCopyContext
                    let recipeToAdd = displayedMeal
                    Task {
                        guard let result = await viewModel.addToHome(recipeToAdd, context: context) else { return }
                        onHomeMealAdded(result.homeMealId)
                    }
                } label: {
                    Label("Add to Home", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
            case .adding:
                Button {} label: {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                        Text("Adding")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
                .disabled(true)
            case .added(let homeMealId):
                Button {

                        guard viewModel.isVisibilityScopeCurrent,
                              viewModel.addStates[meal.id] == .added(homeMealId: homeMealId) else { return }

                    dismiss()
                    onOpenHomeMeal(homeMealId)
                } label: {
                    Label("Open Recipe", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
            }
        }
        .disabled(!viewModel.isVisibilityScopeCurrent)
    }

    private func metadataGrid(for meal: GlobalMeal) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 10)], spacing: 10) {
            if !meal.mealTypes.isEmpty {
                let mealTypeText = meal.mealTypeValues.isEmpty ? meal.mealTypes.joined(separator: ", ") : meal.mealTypeValues.map(\.displayName).joined(separator: ", ")
                detailPill(mealTypeText, systemImage: "fork.knife")
            }
            if let cuisine = meal.cuisine, !cuisine.isEmpty {
                detailPill(cuisine, systemImage: "globe.americas")
            }
            if let prep = meal.prepTimeMinutes {
                detailPill("Prep \(prep) min", systemImage: "clock")
            }
            if let cook = meal.cookTimeMinutes {
                detailPill("Cook \(cook) min", systemImage: "flame")
            }
            if let total = meal.resolvedTotalTimeMinutes {
                detailPill("Total \(total) min", systemImage: "timer")
            }
            if let servings = meal.servings {
                detailPill("Serves \(servings)", systemImage: "person.2")
            }
        }
    }

    private func detailPill(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.bold))
            .foregroundStyle(HomeyTheme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeyTheme.primarySoft, in: RoundedRectangle(cornerRadius: HomeyRadius.control, style: .continuous))
    }

    private func detailRow(_ title: String, value: String, systemImage: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(HomeyTheme.textSecondary)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HomeyTheme.textPrimary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(HomeyTheme.primary)
        }
    }
}

private struct GlobalMealPhotoView: View {
    let path: String?
    @State private var didFail = false

    var body: some View {
        ZStack {
            if let imageURL, !didFail {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        fallback.onAppear { didFail = true }
                    case .empty:
                        ProgressView().tint(HomeyTheme.primary)
                    @unknown default:
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onChange(of: path) { _, _ in
            didFail = false
        }
    }

    private var imageURL: URL? {
        guard let path = path?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty,
              let url = URL(string: path),
              ["http", "https"].contains(url.scheme?.lowercased()) else {
            return nil
        }
        return url
    }

    private var fallback: some View {
        ZStack {
            LinearGradient(
                colors: [HomeyTheme.borderSubtle.opacity(0.82), HomeyTheme.primarySoft],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "fork.knife")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(HomeyTheme.primary)
        }
        .accessibilityHidden(true)
    }

}

private struct GlobalMealsFiltersView: View {
    @Binding var filters: GlobalMealsFilters
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Cuisine") {
                    TextField("Any cuisine", text: $filters.cuisine)
                        .textInputAutocapitalization(.words)
                }

                Section("Total Time") {
                    Picker("Total Time", selection: $filters.maximumTotalTimeMinutes) {
                        Text("Any").tag(Int?.none)
                        Text("Under 15 min").tag(Int?.some(15))
                        Text("Under 30 min").tag(Int?.some(30))
                        Text("Under 60 min").tag(Int?.some(60))
                    }
                }

                Section("Source Type") {
                    Picker("Source Type", selection: $filters.sourceType) {
                        Text("Any").tag(String?.none)
                        Text("URL").tag(String?.some("url"))
                        Text("Manual").tag(String?.some("manual"))
                    }
                }

                Section("Sort") {
                    Picker("Sort", selection: $filters.sort) {
                        ForEach(GlobalMealsSort.allCases) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") {
                        filters = GlobalMealsFilters()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct CommunityRecipesIntroCard: View {
    let recipeCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles")
                .font(.title2.weight(.semibold))
                .foregroundStyle(HomeyTheme.primary)
                .frame(width: 48, height: 48)
                .background(HomeyTheme.primarySoft, in: RoundedRectangle(cornerRadius: HomeyRadius.button, style: .continuous))

            Text("Community Recipes")
                .font(.title2.weight(.bold))
                .foregroundStyle(HomeyTheme.textPrimary)

            Text("Discover recipes shared by Homey families around the world.")
                .font(.subheadline)
                .foregroundStyle(HomeyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                Label(recipeCount == 0 ? "Total community recipes" : "\(recipeCount) community recipes loaded", systemImage: "book.closed")
                Label("Discover new meals", systemImage: "magnifyingglass")
                Label("One tap to add to your Home", systemImage: "plus.circle")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(HomeyTheme.textSecondary)
        }
        .padding(18)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }
}

private struct GlobalMealInfoCard: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.headline.weight(.semibold))
                .foregroundStyle(HomeyTheme.primary)
                .frame(width: 38, height: 38)
                .background(HomeyTheme.primarySoft, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(HomeyTheme.textPrimary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(HomeyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }
}

private struct GlobalMealMessageCard: View {
    let title: String
    let message: String
    let systemImage: String
    var buttonTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous)
                .fill(HomeyTheme.primarySoft)
                .frame(width: 58, height: 58)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(HomeyTheme.primary)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(HomeyTheme.textPrimary)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(HomeyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let buttonTitle {
                Button(buttonTitle) {
                    action?()
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
                .frame(width: 190)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 210, alignment: .leading)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }
}

private struct GlobalMealStatusBanner: View {
    let message: String
    let homeMealId: UUID?
    let onOpenHomeMeal: (UUID) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(HomeyTheme.success)
            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomeyTheme.textPrimary)
            Spacer()
            if let homeMealId {
                Button("View Recipe") {
                    onOpenHomeMeal(homeMealId)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(HomeyTheme.primary)
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }
}

private struct GlobalMealDetailSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(HomeyTheme.textPrimary)
            VStack(alignment: .leading, spacing: 10) {
                content
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }
}

private struct GlobalMealSkeletonCard: View {
    let width: CGFloat?
    var imageHeight: CGFloat = 138

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: HomeyRadius.card, style: .continuous)
                .fill(HomeyTheme.borderSubtle.opacity(0.35))
                .frame(height: imageHeight)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(HomeyTheme.borderSubtle.opacity(0.35))
                .frame(height: 18)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(HomeyTheme.borderSubtle.opacity(0.24))
                .frame(width: 120, height: 14)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(HomeyTheme.borderSubtle.opacity(0.28))
                .frame(height: 36)
        }
        .padding(14)
        .frame(width: width)
        .dashboardCard(cornerRadius: HomeyRadius.page)
        .redacted(reason: .placeholder)
    }
}

private extension GlobalRecipeIngredient {
    var displayText: String {
        var parts: [String] = []
        if !displayQuantity.isEmpty {
            parts.append(displayQuantity)
        }
        parts.append(ingredientName)
        if let preparation, !preparation.isEmpty {
            if let name = parts.popLast() { parts.append(name + ", " + preparation) }
        }
        if isOptional {
            parts.append("optional")
        }
        return parts.joined(separator: " ")
    }
}

private extension GlobalMealAddResult {
    var homeMealId: UUID {
        switch self {
        case .added(let homeMealId), .alreadyExists(let homeMealId), .addedPhotoCopyFailed(let homeMealId):
            return homeMealId
        }
    }
}
