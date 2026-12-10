import Foundation

@MainActor final class VisibilityBackend: RecipeV2Transport {
    let id = UUID()
    var owner = UUID(), actor = UUID()
    var visible = true, status = "active", fails = false, loseReply = false, mismatch = false
    var managementCount = 1
    var calls: [(String, Data)] = []
    var suspend = false
    var waiter: CheckedContinuation<Void, Never>?
    var afterWrite: (() -> Void)?
    func call<P: Encodable, R: Decodable & Sendable>(_ name: String, params: P) async throws -> R {
        let data = try JSONEncoder().encode(params); calls.append((name, data))
        precondition(["get_my_community_recipe_management", "set_global_recipe_visibility"].contains(name), "No DELETE or save fallback")
        if suspend { await withCheckedContinuation { waiter = $0 } }
        if fails || actor != owner { throw RecipeV2ClientError.invalidIdentity }
        let result: Any
        if name == "get_my_community_recipe_management" {
            result = (0..<managementCount).map { index in
                ["global_recipe_id": index == 0 ? id.uuidString : UUID().uuidString, "title": "My contribution", "status": status, "display_on_community": visible, "revision": 3] as [String:Any]
            }
        } else {
            let object = try JSONSerialization.jsonObject(with: data) as! [String:Any]
            precondition(Set(object.keys) == ["requested_global_recipe_id", "requested_display_on_community"])
            precondition(object["requested_global_recipe_id"] as? String == id.uuidString)
            let desired = object["requested_display_on_community"] as! Bool
            if desired && status != "active" { throw RecipeSaveOwnerError.rejected }
            visible = desired
            afterWrite?()
            if loseReply { loseReply = false; throw URLError(.timedOut) }
            result = ["global_recipe_id": id.uuidString, "status": status, "display_on_community": mismatch ? !desired : desired]
        }
        return try JSONDecoder().decode(R.self, from: JSONSerialization.data(withJSONObject: result))
    }
}
@MainActor final class ScopeProbe {
    var valid = true
    func validate() throws { if !valid { throw RecipeSaveOwnerError.scopeChanged } }
}
@MainActor final class VisibilityEvents { var confirmed = 0, invalidated = 0 }
@MainActor final class VisibilityFeed: GlobalMealsServicing {
    var rows: [GlobalMeal] = []
    var pages = 0, suspendPage = false
    var pageWaiter: CheckedContinuation<Void, Never>?
    var detailWaiter: CheckedContinuation<Void, Never>?
    var suspendDetail = false
    var fails = false
    func fetchTrending(limit: Int) async throws -> [GlobalMeal] { if fails { throw URLError(.badServerResponse) }; return rows }
    func fetchMeals(page: Int, pageSize: Int, filters: GlobalMealsFilters, selectedMealType: MealType?, searchText: String) async throws -> [GlobalMeal] {
        pages += 1; let snapshot = rows
        if suspendPage { await withCheckedContinuation { pageWaiter = $0 } }
        if fails { throw URLError(.badServerResponse) }
        return snapshot
    }
    func fetchGlobalMeal(globalMealId: UUID) async throws -> GlobalMeal { rows.first! }
    func fetchDetail(globalMealId: UUID) async throws -> GlobalMealDetail {
        let snapshot = rows.first!
        if suspendDetail { await withCheckedContinuation { detailWaiter = $0 } }
        if fails { throw URLError(.badServerResponse) }
        return .init(meal: snapshot, recipe: snapshot, ingredients: snapshot.ingredients, steps: snapshot.steps)
    }
    func fetchExistingHomeMeal(homeId: UUID, globalMealId: UUID) async throws -> Meal? { nil }
    func fetchExistingHomeMeals(homeId: UUID) async throws -> [Meal] { [] }
    func addGlobalMealToHome(globalMeal: GlobalMeal, homeId: UUID) async throws -> GlobalMealAddResult { .added(homeMealId: UUID()) }
    func addGlobalMealToHome(globalMeal: GlobalMeal, homeId: UUID, context: RecipeSaveContext?) async throws -> GlobalMealAddResult { try await addGlobalMealToHome(globalMeal: globalMeal, homeId: homeId) }
    func saveCommunityRecipe(draft: MealEditorDraft) async throws -> UUID { UUID() }
    func deleteCommunityRecipe(globalMealId: UUID) async throws { preconditionFailure("No modern feed DELETE") }
}

@main struct CommunityVisibilityChecks {
    @MainActor static func main() async throws {
        var n = 0
        func check(_ condition: Bool, _ label: String) { precondition(condition, label); n += 1 }
        func object(id: UUID, owner: UUID, visible: Bool? = true, status: String = "active") -> [String:Any] {
            var row: [String:Any] = ["id": id.uuidString, "title": "Synthetic Community recipe", "meal_types": [], "keywords": [], "ingredients": [], "steps": [],
                "source_type": "user", "status": status, "created_by": owner.uuidString, "save_count": 0, "created_at": 0, "updated_at": 0]
            if let visible { row["display_on_community"] = visible }
            return row
        }
        func recipe(_ object: [String:Any]) throws -> GlobalMeal { try JSONDecoder().decode(GlobalMeal.self, from: JSONSerialization.data(withJSONObject: object)) }
        func detail(_ row: GlobalMeal) -> GlobalMealDetail { .init(meal: row, recipe: row, ingredients: row.ingredients, steps: row.steps) }
        let backend = VisibilityBackend(); backend.actor = backend.owner
        let scope = RecipeSaveScope(userID: backend.owner, homeID: UUID(), generation: "first")
        let probe = ScopeProbe(), model = CommunityRecipeVisibilityModel(), events = VisibilityEvents()
        let service = HomeyRecipeV2Service(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true })
        model.configure(scope: scope, service: service, validate: probe.validate)
        let changed = NotificationCenter.default.addObserver(forName: CommunityVisibilityRouting.changed, object: nil, queue: nil) { _ in MainActor.assumeIsolated { events.confirmed += 1 } }
        let invalidated = NotificationCenter.default.addObserver(forName: CommunityVisibilityRouting.invalidated, object: nil, queue: nil) { _ in MainActor.assumeIsolated { events.invalidated += 1 } }
        defer { NotificationCenter.default.removeObserver(changed); NotificationCenter.default.removeObserver(invalidated) }
        check(model.canHide(creatorID: backend.owner), "Creator Hide allowed")
        check(!model.canHide(creatorID: UUID()) && !model.canHide(creatorID: nil), "Noncreator/missing creator excluded")
        check(!model.matches(userID: UUID(), homeID: scope.homeID, generation: "first"), "Wrong-user metadata not renderable")
        check(!model.matches(userID: backend.owner, homeID: UUID(), generation: "first"), "Wrong-Home metadata not renderable")
        model.requestHide(id: backend.id, creatorID: backend.owner)
        check(model.pendingHide?.id == backend.id && backend.calls.isEmpty, "Confirmation prepares no write")
        model.cancelHide()
        check(!(await model.confirmHide()) && backend.calls.isEmpty, "Cancel makes no write")
        await model.load()
        check(model.items.count == 1 && model.hasLoaded, "Only management metadata loaded")
        check(Set(Mirror(reflecting: model.items[0]).children.compactMap(\.label)) == ["globalRecipeID","title","status","displayOnCommunity","revision"], "Management has no hidden content, photos, creator override or Home payload")
        backend.managementCount = 100; await model.load()
        check(model.items.count == 100, "Management accepts its exact 100-record bound")
        backend.managementCount = 101; await model.load()
        check(model.items.isEmpty && model.errorMessage != nil, "Oversized management response fails closed")
        backend.managementCount = 1; await model.load()
        model.requestHide(id: backend.id, creatorID: backend.owner)
        let hidden = await model.confirmHide()
        check(hidden && !backend.visible && events.confirmed == 1, "Hide waits for validated false result")
        check(!model.items[0].displayOnCommunity && model.canShow(model.items[0]), "Own active hidden record remains restorable metadata")
        let staleRestoreItem = model.items[0]
        let shown = await model.show(model.items[0])
        check(shown && backend.visible && events.confirmed == 2, "Show true refreshes authoritative metadata")
        check(!model.canShow(model.items[0]) && !model.canShow(staleRestoreItem), "Visible record and stale hidden item have no restore action")
        let beforeWrong = backend.calls.count
        check(!(await model.hide(id: backend.id, creatorID: UUID())) && backend.calls.count == beforeWrong, "Noncreator causes no RPC")
        backend.fails = true
        check(!(await model.hide(id: backend.id, creatorID: backend.owner)) && events.confirmed == 2, "Failed Hide never reports confirmed success")
        check(model.items.isEmpty && !model.hasLoaded && model.feedback != nil, "Failed reconciliation clears restoration evidence")
        check(events.invalidated == 1, "Unknown visibility invalidates public snapshots without claiming a hide")
        backend.fails = false; backend.loseReply = true
        check(!(await model.hide(id: backend.id, creatorID: backend.owner)) && !backend.visible, "Lost response is not treated as success")
        check(!model.items[0].displayOnCommunity && events.confirmed == 2, "Unknown outcome reconciles management only")
        for status in ["rejected", "needs_review", "duplicate", "candidate"] {
            backend.status = status; await model.load()
            let before = backend.calls.count
            let eligible = model.canShow(model.items[0]), restored = await model.show(model.items[0])
            check(!eligible && !restored && backend.calls.count == before, "Nonactive restoration denied before RPC")
        }
        backend.status = "active"; await model.load()
        let oldRestore = model.items[0]
        let newHomeScope = RecipeSaveScope(userID: scope.userID, homeID: UUID(), generation: "new-home")
        model.configure(scope: newHomeScope, service: service, validate: probe.validate); await model.load()
        let beforeOldTap = backend.calls.count
        check(!(await model.show(oldRestore, expectedScope: scope)) && backend.calls.count == beforeOldTap, "Queued restore cannot cross Home scope even for the same global metadata")
        model.configure(scope: scope, service: service, validate: probe.validate); await model.load(); backend.status = "rejected"
        check(!(await model.show(model.items[0])) && !backend.visible, "Server denies a status race")
        backend.status = "active"; backend.actor = UUID(); await model.load()
        check(model.items.isEmpty, "Wrong authenticated actor exposes no management data")
        backend.actor = backend.owner; probe.valid = false
        let beforeScope = backend.calls.count
        check(!(await model.hide(id: backend.id, creatorID: backend.owner)) && backend.calls.count == beforeScope, "Changed account/Home prevents RPC")
        probe.valid = true; model.configure(scope: scope, service: service, validate: probe.validate)
        model.requestHide(id: backend.id, creatorID: backend.owner)
        let oldConfirmation = model.takeHideConfirmation()!
        model.configure(scope: .init(userID: backend.owner, homeID: scope.homeID, generation: "new-session"), service: service, validate: probe.validate)
        check(!(await model.confirmHide(oldConfirmation)), "Old confirmation cannot cross session generation")
        model.configure(scope: scope, service: service, validate: probe.validate)
        backend.suspend = true
        let mutation = Task { await model.hide(id: backend.id, creatorID: backend.owner) }
        while backend.waiter == nil { await Task.yield() }
        let pendingCalls = backend.calls.count, confirmedBefore = events.confirmed
        let repeated = await model.hide(id: backend.id, creatorID: backend.owner)
        check(model.busyID == backend.id && !repeated && backend.calls.count == pendingCalls, "Pending/repeated taps do not create a second mutation")
        model.invalidate(); backend.suspend = false; backend.waiter?.resume(); backend.waiter = nil
        check(!(await mutation.value) && model.items.isEmpty && events.confirmed == confirmedBefore && model.feedback == nil, "Stale completion cannot publish data, success or notifications")
        model.configure(scope: scope, service: service, validate: probe.validate)
        backend.afterWrite = { probe.valid = false }
        check(!(await model.hide(id: backend.id, creatorID: backend.owner)) && model.items.isEmpty, "Postflight scope change retires state")
        backend.afterWrite = nil; probe.valid = true
        model.configure(scope: scope, service: service, validate: probe.validate)
        backend.mismatch = true
        let confirmations = events.confirmed
        check(!(await model.hide(id: backend.id, creatorID: backend.owner)) && events.confirmed == confirmations, "Mismatched visibility reply is never success")
        backend.mismatch = false
        backend.suspend = true
        let oldManagement = Task { await model.load() }
        while backend.waiter == nil { await Task.yield() }
        let heldCount = backend.calls.count
        await model.load()
        check(backend.calls.count == heldCount && model.isLoading, "Duplicate management loads are coalesced")
        model.invalidate(); backend.suspend = false; backend.waiter?.resume(); backend.waiter = nil
        await oldManagement.value
        check(model.items.isEmpty && !model.hasLoaded, "Late management load cannot restore old-session metadata")
        let access = CommunityRecipeAccess()
        let row = try recipe(object(id: backend.id, owner: backend.owner))
        await access.refresh(id: row.id, load: { detail(row) }, validate: probe.validate)
        check(access.detail?.meal.id == row.id, "Validated visible detail can render")
        await access.refresh(id: row.id, load: { throw URLError(.notConnectedToInternet) }, validate: probe.validate)
        check(access.detail == nil && !access.loading, "Failed public read clears old content")
        let hiddenRow = try recipe(object(id: row.id, owner: backend.owner, visible: false))
        await access.refresh(id: row.id, load: { detail(hiddenRow) }, validate: probe.validate)
        check(access.detail == nil, "Hidden public response cannot render")
        let missingVisibility = try recipe(object(id: row.id, owner: backend.owner, visible: nil))
        await access.refresh(id: row.id, load: { detail(missingVisibility) }, validate: probe.validate)
        check(access.detail == nil, "Modern detail requires explicit true visibility")
        await access.refresh(id: UUID(), load: { detail(row) }, validate: probe.validate)
        check(access.detail == nil, "Wrong detail identity denied")
        var detailReply: CheckedContinuation<Void,Never>?
        let staleDetail = Task { await access.refresh(id: row.id, load: { await withCheckedContinuation { detailReply = $0 }; return detail(row) }, validate: probe.validate) }
        while detailReply == nil { await Task.yield() }
        access.invalidate(); detailReply?.resume()
        await staleDetail.value
        check(access.detail == nil, "Late detail cannot restore invalidated content")

        // Execute the actual production query/Delete methods against a recorder.
        let reader = GlobalMealsService()
        RecipeV2Capability.hosted = .available
        QueryProbe.reset(try JSONSerialization.data(withJSONObject: [object(id: row.id, owner: backend.owner)]))
        _ = try await reader.fetchTrending(limit: 10)
        _ = try await reader.fetchMeals(page: 0, pageSize: 24, filters: .init(), selectedMealType: nil, searchText: "Synthetic")
        check(QueryProbe.requests.allSatisfy { $0.filters["status"] == "active" && $0.filters["display_on_community"] == "true" }, "Modern trending/browse/search use active plus visible")
        QueryProbe.reply = try JSONSerialization.data(withJSONObject: object(id: row.id, owner: backend.owner))
        _ = try await reader.fetchGlobalMeal(globalMealId: row.id)
        _ = try await reader.fetchDetail(globalMealId: row.id)
        check(QueryProbe.requests.suffix(2).allSatisfy { $0.filters["display_on_community"] == "true" && $0.filters["id"] == row.id.uuidString }, "Both direct detail readers apply visibility")
        check(QueryProbe.deletes == 0, "Modern DELETE is unreachable even with capability")
        RecipeV2Capability.hosted = .unavailable
        QueryProbe.reset(Data())
        do { _ = try await reader.fetchTrending(limit: 10); preconditionFailure() } catch RecipeV2ClientError.unavailable { n += 1 }
        check(QueryProbe.constructions == 0 && QueryProbe.authCalls == 0, "Modern route without capability fails before query/Auth")
        let disabled = HomeyRecipeV2Service(transport: backend, isContextCurrent: { true })
        do { _ = try await disabled.setVisibility(.init(globalRecipeID: row.id, displayOnCommunity: false)); preconditionFailure() } catch RecipeV2ClientError.unavailable { n += 1 }
        let sdk = HomeyRecipeV2Service(transport: SupabaseRecipeV2Transport(client: SupabaseClient()), capability: .isolatedSynthetic, isContextCurrent: { true })
        do { _ = try await sdk.management(); preconditionFailure() } catch RecipeV2ClientError.unavailable { n += 1 }
        check(SDKProbe.calls == 0, "Independent hosted transport blocks visibility RPC")

        // Actual feed state rejects stale pages/details after a visibility event.
        RecipeV2Capability.hosted = .available
        let feed = VisibilityFeed(); feed.rows = [row]; feed.suspendPage = true
        let vm = GlobalMealsExploreViewModel(service: feed)
        let context = RecipeSaveContext(scope: scope, isCurrent: { true }, validate: probe.validate)
        vm.configureVisibility(context: context); vm.configure(homeId: scope.homeID, selectedMealType: nil)
        while feed.pageWaiter == nil { await Task.yield() }
        let oldPage = feed.pageWaiter; feed.pageWaiter = nil
        feed.suspendPage = false; feed.rows = []
        vm.communityVisibilityDidChange(id: row.id, visible: false)
        while feed.pages < 2 || vm.isLoadingInitial { await Task.yield() }
        oldPage?.resume()
        for _ in 0..<20 { await Task.yield() }
        check(vm.meals.isEmpty && vm.trendingMeals.isEmpty && vm.selectedDetail == nil, "Hidden card and detail removed; pre-hide page cannot reinsert it")
        feed.rows = [row]; feed.suspendDetail = true
        let oldDetail = Task { await vm.loadDetail(for: row) }
        while feed.detailWaiter == nil { await Task.yield() }
        vm.communityVisibilityDidChange(id: row.id, visible: false)
        feed.suspendDetail = false; feed.detailWaiter?.resume(); feed.detailWaiter = nil
        await oldDetail.value
        check(vm.selectedDetail == nil, "Shared detail generation rejects late pre-hide result")
        vm.invalidateVisibilityScope()
        check(!vm.isVisibilityScopeCurrent && vm.meals.isEmpty && vm.trendingMeals.isEmpty, "Home/account invalidation clears all public snapshots")
        print("PASS: \(n) Community visibility, confirmation, query, DELETE and stale-state assertions")
    }
}
