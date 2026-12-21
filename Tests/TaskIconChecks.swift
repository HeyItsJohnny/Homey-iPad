import Foundation

@main struct TaskIconChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ value: @autoclosure () throws -> Bool, _ label: String) { precondition(try! value(), label); count += 1 }
        func payload<T: Encodable>(_ value: T) throws -> [String: Any] { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any] }
        check(TaskIconCatalog.icons.count == 81 && Set(TaskIconCatalog.icons.map(\.id)).count == 81, "canonical identity count")
        check(TaskIconCatalog.display(nil).id == "checklist" && TaskIconCatalog.display("future-key").id == "checklist", "default and unknown artwork")
        check(TaskIconCatalog.filtered(query: "TOOTH", category: nil).map(\.id).contains("brush-teeth"), "search keywords case folding")
        for category in TaskIconCatalog.categories {
            check(!TaskIconCatalog.filtered(query: "", category: category).isEmpty, "populated category")
            check(TaskIconCatalog.filtered(query: "", category: category).allSatisfy { $0.category == category }, "category isolation")
        }
        check(TaskIconCatalog.filtered(query: "zz-no-match", category: nil).isEmpty, "empty search")
        let picker = IconPickerProbe()
        let writesBeforeSelection = Probe.names.count
        picker.select("brush-teeth")
        picker.select("broom")
        picker.select(nil)
        picker.select(nil)
        if TaskIconActivation.hostedContractsVerified {
            check(picker.dismissedSelections == ["brush-teeth", "broom", nil, nil], "each tap updates before dismissal, including repeated Default")
            check(picker.selection == nil, "Default clears parent draft")
        } else {
            check(picker.selection == "broom" && picker.dismissedSelections.isEmpty, "unavailable picker cannot change draft")
        }
        check(Probe.names.count == writesBeforeSelection, "selection never writes before parent Save")
        var original = ChoreTemplateDraft(id: UUID(), homeId: Probe.actor, title: "Synthetic recurring chore", frequency: .weekly, startDate: Date(), weekdays: [2,4], timezone: "UTC", assigneeIds: [UUID(), UUID()])
        original.iconKey = "future-key"
        var edited = original; edited.iconKey = "brush-teeth"
        check(edited.isIconOnlyChange(from: original), "pure metadata recognized")
        edited.pointsValue += 1; check(!edited.isIconOnlyChange(from: original), "points cannot use metadata exception")
        edited = original; edited.iconKey = nil
        check(edited.isIconOnlyChange(from: original), "explicit default clears key")
        edited.weekdays = [3]; check(!edited.isIconOnlyChange(from: original), "recurrence cannot use metadata exception")
        edited = original; edited.iconKey = "broom"; edited.assigneeIds = [UUID()]
        check(!edited.isIconOnlyChange(from: original), "assignments cannot use metadata exception")
        let legacy = SaveChoreTemplateRPCParameters(draft: original)
        check(try payload(legacy).count == 26, "retained 26 argument signature")
        let modern = try payload(TaskIconSaveParameters(base: legacy, iconKey: "brush-teeth"))
        check(modern.count == 27 && modern["requested_icon_key"] as? String == "brush-teeth", "atomic chore wrapper")
        check((modern["requested_assignee_ids"] as? [String])?.count == 2, "permanent multiple beneficiaries retained")
        let classified = ClassifiedTaskIconParameters(base: legacy, itemType: .task)
        check(try payload(classified).count == 27 && payload(TaskIconSaveParameters(base: classified, iconKey: nil)).count == 28, "classified task wrapper signature")
        let daily = DailyTaskSaveParameters(homeID: Probe.actor, taskID: nil, name: "Synthetic daily", points: 2, assigneeIDs: original.assigneeIds)
        let dailyJSON = try payload(TaskIconSaveParameters(base: daily, iconKey: nil))
        check(dailyJSON.count == 6 && dailyJSON["requested_icon_key"] is NSNull && dailyJSON["requested_task_id"] is NSNull, "daily explicit nullable values")
        check(try payload(SetTaskIconParameters(homeID: Probe.actor, recordID: Probe.result, engine: "daily", iconKey: "future-key"))["requested_icon_key"] as? String == "future-key", "raw unfamiliar keys never rewritten")
        let row = try JSONDecoder().decode(DailyTaskRow.self, from: Data("{\"task_id\":\"\(UUID())\",\"task_name\":\"Daily\",\"points\":1,\"user_id\":\"\(UUID())\",\"is_completed\":false,\"icon_key\":\"future-key\"}".utf8))
        check(row.iconKey == "future-key" && MemberDailyTask(row: row).iconKey == "future-key", "daily projection retains raw key")
        let old = try JSONDecoder().decode(DailyTaskRow.self, from: Data("{\"task_id\":\"\(UUID())\",\"task_name\":\"Daily\",\"points\":1,\"user_id\":\"\(UUID())\",\"is_completed\":false}".utf8))
        check(old.iconKey == nil, "legacy optional field compatibility")
        let home = UUID(), beneficiary = UUID(), occurrence = UUID()
        let assignment: [String: Any] = ["occurrence_id": occurrence.uuidString, "assignee_user_id": beneficiary.uuidString,
            "assignee_name": "No-login person", "title": "Recurring task", "item_type": "task", "due_local_date": "2026-12-14",
            "status": "awaiting_approval", "points": 7, "requires_approval": true, "requires_photo": false, "icon_key": "future-key"]
        let boardJSON = try JSONSerialization.data(withJSONObject: ["contract_version": 1,"home_id": home.uuidString,"week_start": "2026-12-14","timezone": "UTC","assignments": [assignment]])
        let board = try JSONDecoder().decode(HouseholdHubWeek.self, from: boardJSON)
        try board.validate(home: home, monday: "2026-12-14")
        let snapshot = try board.snapshot()
        check(snapshot.occurrences.first?.iconKey == "future-key", "restricted projection retains raw optional metadata")
        check(snapshot.assignments.first?.userID == beneficiary && snapshot.assignments.first?.status == .awaitingApproval, "icon never changes permanent beneficiary or pending status")
        check(snapshot.occurrences.first?.points == 7, "task points remain unchanged by icon projection")
        let week = try WeeklyTasksWeek(containing: HouseholdHubDate.logical("2026-12-14", timezone: "UTC"), timezone: "UTC")
        let scope = WeeklyTasksScope(homeID: home, userID: Probe.actor, homeGeneration: UUID(), accountGeneration: UUID(), timezone: "UTC", role: "homey_household_hub")
        check(WeeklyTasksProjection.rows(snapshot, scope: scope, week: week).first?.occurrence.iconKey == "future-key", "member-specific board retains presentation key")
        let native: (TaskIconSaveRoute, String) = (.chore, "save_chore_template_with_icon")
        if TaskIconActivation.hostedContractsVerified {
            check(TaskIconActivation.columns("id")=="id,icon_key", "verified columns only")
            _ = try await TaskIconPersistence.save(route: native.0, parameters: legacy, key: "broom")
            check(Probe.names == [native.1], "one atomic request, never a post-save icon race")
            check(Probe.payloads.last?["requested_icon_key"] as? String == "broom", "actual adapter explicit icon")
            Probe.names = []
            _ = try await TaskIconPersistence.save(route: .classified, parameters: classified, key: nil)
            check(Probe.names == ["save_classified_chore_template_with_icon"], "classified route exact")
            Probe.names = []
            _ = try await TaskIconPersistence.save(route: .daily, parameters: daily, key: nil)
            check(Probe.names == ["save_daily_task_with_icon"], "daily separate engine route")
            Probe.names = []
            try await TaskIconPersistence.set(homeID: Probe.actor, recordID: Probe.result, engine: .template, key: "broom")
            check(Probe.names == ["set_task_icon"], "pure icon has no structural save/generate/refresh/points")
            Probe.names = []
            try await TaskIconPersistence.set(homeID: Probe.actor, recordID: Probe.result, engine: .daily, key: nil)
            check(Probe.names == ["set_task_icon"] && Probe.payloads.last?["requested_icon_key"] is NSNull, "metadata Default is one explicit nullable write")
            Probe.names = []; Probe.fail = true
            do { try await TaskIconPersistence.set(homeID: Probe.actor, recordID: Probe.result, engine: .template, key: "broom"); preconditionFailure("unconfirmed metadata save accepted") } catch { count += 1 }
            check(Probe.names == ["set_task_icon"], "metadata failure propagates without retry or structural fallback")
            Probe.fail = false
            let callCount = Probe.names.count
            Probe.role = "homey_household_hub"
            do { try await TaskIconPersistence.set(homeID: Probe.actor, recordID: Probe.result, engine: .daily, key: nil); preconditionFailure("restricted role wrote parent metadata") } catch { count += 1 }
            check(Probe.names.count == callCount, "restricted role denied before parent RPC")
            Probe.role = "authenticated"; Probe.fail = true; Probe.names = []
            do { _ = try await TaskIconPersistence.save(route: .daily, parameters: daily, key: "broom"); preconditionFailure("failed modern save accepted") } catch { count += 1 }
            check(Probe.names == ["save_daily_task_with_icon"], "modern failure never retries legacy")
        } else {
            check(TaskIconActivation.columns("id")=="id", "OFF excludes unverified column")
            do { try await TaskIconPersistence.set(homeID: Probe.actor, recordID: Probe.result, engine: .daily, key: nil); preconditionFailure("OFF metadata write") } catch TaskIconError.unavailable { count += 1 }
            check(Probe.names.isEmpty && Probe.authCalls == 0, "OFF metadata denied before SDK")
            do { _ = try await TaskIconPersistence.save(route: .daily, parameters: daily, key: "broom"); preconditionFailure("OFF selection saved") } catch TaskIconError.unavailable { count += 1 }
            check(Probe.names.isEmpty, "OFF nonnil new selection cannot write")
            _ = try await TaskIconPersistence.save(route: .daily, parameters: daily, key: nil)
            check(Probe.names == ["save_daily_task"], "OFF preserves existing separate daily engine")
        }
        print("PASS: \(count) actual icon catalog/payload/persistence assertions; gate \(TaskIconActivation.hostedContractsVerified ? "production ON" : "isolated OFF")")
    }
}
