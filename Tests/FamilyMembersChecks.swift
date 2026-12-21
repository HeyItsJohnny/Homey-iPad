import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main struct FamilyMembersChecks {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ value: @autoclosure () throws -> Bool, _ label: String) { precondition(try! value(), label); checks += 1 }
        func json(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value) }
        let home = UUID(), actor = UUID(), child = UUID(), sibling = UUID(), otherAdult = UUID(), session = UUID(), occurrence = UUID()
        let now = ISO8601DateFormatter().date(from: "2026-12-16T12:00:00Z")!, monday = "2026-12-14"
        for (width, columns) in [(1072.0, 3), (842, 3), (788, 3), (787, 2), (652, 2), (520, 2), (519, 1), (320, 1), (0, 1)] {
            let layout = ChoresMemberCardLayout(availableWidth: width)
            check(layout.visibleCount == columns, "carousel uses container width and readable column breakpoints")
            check(abs(layout.cardWidth * CGFloat(columns) + ChoresMemberCardLayout.spacing * CGFloat(columns - 1) - width) < 0.001, "whole cards and gaps exactly fill the viewport")
        }
        let wide = ChoresMemberCardLayout(availableWidth: 1072)
        for count in 1...6 {
            let contentWidth = CGFloat(count) * wide.cardWidth + CGFloat(count - 1) * ChoresMemberCardLayout.spacing
            check(count <= 3 ? contentWidth <= 1072.001 : contentWidth > 1072, "one through three retain one-third sizing; four through six scroll")
        }
        check(ChoresMemberCardLayout(availableWidth: 842, minimumCardWidth: 320).visibleCount == 2, "accessibility text gets wider cards")
        let oldIDs = [actor, child, sibling, otherAdult]
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: oldIDs + [UUID()]) == child, "member addition retains horizontal position")
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: oldIDs.reversed()) == child, "member reorder retains stable identity")
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: [actor, sibling, otherAdult]) == sibling, "removed visible member advances to its neighbor")
        check(ChoresMemberCardLayout.retainedMemberID(otherAdult, previous: oldIDs, updated: [actor, child]) == child, "removed final cards clamp to remaining member")
        check(ChoresMemberCardLayout.retainedMemberID(child, previous: oldIDs, updated: []) == nil, "empty roster clears scroll target")
        check(ChoresMemberCardLayout.retainedMemberID(nil, previous: [], updated: oldIDs) == nil, "initial roster keeps native leading position")
        let principal = HouseholdHubPrincipal(project: "czddjigvnliclcjyxqoc", userID: UUID(), sessionID: session, authExpiresAt: now.addingTimeInterval(3600))
        func person(_ id: UUID, _ name: String) -> [String: Any] { ["id": id.uuidString, "display_name": name, "avatar_base64": NSNull()] }
        let people = [person(actor, "Parent"), person(child, "First Child"), person(sibling, "Second Child"), person(otherAdult, "Other Adult")]
        let rosterData = json(["contract_version": 1, "home_id": home.uuidString, "members": people])
        let roster = try JSONDecoder().decode(HouseholdHubFamilyRoster.self, from: rosterData)
        try roster.validate(home: home)
        check(roster.members.count == 4, "two no-login children and adults")
        check(roster.members[1].initials == "FC" && roster.members[1].avatarData == nil, "initials fallback")
        for bad in [json(["contract_version": 2, "home_id": home.uuidString, "members": people]),
                    json(["contract_version": 1, "home_id": UUID().uuidString, "members": people]),
                    json(["contract_version": 1, "home_id": home.uuidString, "members": people + [people[0]]]),
                    json(["contract_version": 1, "home_id": home.uuidString, "members": (0..<101).map { _ in person(UUID(), "Extra") }]),
                    json(["contract_version": 1, "home_id": home.uuidString, "members": [["id": child.uuidString, "display_name": "Child", "avatar_base64": String(repeating: "A", count: 22401)]]])] {
            do { let r = try JSONDecoder().decode(HouseholdHubFamilyRoster.self, from: bad); try r.validate(home: home); preconditionFailure("invalid roster accepted") } catch { checks += 1 }
        }
        let invalidAvatar = HouseholdHubFamilyMember(id: child, display_name: "First Child", avatar_base64: "broken")
        check(invalidAvatar.avatarData == nil, "malformed avatar fallback")
        check(FamilyMemberPhoto.preview(Data(repeating: 0, count: 16385)) == nil, "oversized private image denied")
        check(FamilyMemberPhoto.preview(Data([0xff, 0xd8, 0xff, 0])) == nil, "corrupt JPEG fallback")
        let color = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: color, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let raw = NSMutableData(), destination = CGImageDestinationCreateWithData(raw, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil); check(CGImageDestinationFinalize(destination), "synthetic JPEG creation")
        let jpeg = try FamilyMemberPhoto.thumbnail(raw as Data)
        check(jpeg.count <= 16384 && FamilyMemberPhoto.preview(jpeg) != nil, "actual bounded private JPEG thumbnail downsampling")

        func record(auth: UUID?) throws -> FamilyMemberRecord {
            try JSONDecoder().decode(FamilyMemberRecord.self, from: json(["id": child.uuidString, "membership_id": sibling.uuidString, "home_id": home.uuidString,
                "role": "member", "display_name": "First Child", "auth_user_id": auth?.uuidString as Any? ?? NSNull(), "login_connected": auth != nil, "revision": 1]))
        }
        let before = try record(auth: nil), after = try record(auth: actor)
        try before.validate(homeID: home); try after.validate(homeID: home)
        check(before.id == after.id && before.membershipID == after.membershipID, "later account connection preserves permanent identity")
        check(!before.display(currentUserID: actor).isCurrentUser && after.display(currentUserID: actor).isCurrentUser, "self mapping uses optional Auth link")
        check(after.display(currentUserID: actor).userId == child && after.authUserID == actor && child != actor, "beneficiary distinct from authenticated parent")
        let save = SaveFamilyMemberParameters(homeID: home, memberID: nil, requestID: UUID(), revision: nil, firstName: "Child", lastName: "", displayName: "", avatarBase64: nil)
        let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(save)) as! [String: Any]
        check(payload["requested_member_id"] is NSNull && payload["requested_revision"] is NSNull && payload["requested_avatar_base64"] is NSNull, "exact explicit nullable save contract")
        let request = HouseholdHubRequest.familyMembers(capability: .init(value: "synthetic-capability"))
        let params = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as! [String: String]
        check(request.name == "get_household_hub_family_members" && params == ["requested_capability": "synthetic-capability"], "only narrow capability roster RPC")
        check(request.enabled, "reviewed production Family Members readiness enabled")
        let wrongProject = HouseholdHubPrincipal(project: "wrong", userID: principal.userID, sessionID: principal.sessionID, authExpiresAt: principal.authExpiresAt)
        let beforeSDK = SDKProbe.accesses
        do { _ = try await SupabaseHouseholdHubTransport().send(request, principal: wrongProject); preconditionFailure("wrong project accepted") }
        catch HouseholdHubError.restrictedSessionRequired { checks += 1 }
        check(SDKProbe.accesses == beforeSDK, "wrong project denied before SDK access")

        func board() -> Data {
            json(["contract_version": 1, "home_id": home.uuidString, "week_start": monday, "timezone": "America/Los_Angeles", "assignments": [child, sibling].map { id in
                ["occurrence_id": occurrence.uuidString, "assignee_user_id": id.uuidString, "assignee_name": "Legacy name", "title": "Shared work", "item_type": "task", "due_local_date": monday, "status": "assigned", "points": 3, "requires_approval": true, "requires_photo": false] as [String: Any]
            }])
        }
        let b = try JSONDecoder().decode(HouseholdHubWeek.self, from: board())
        let merged = try roster.merging(b.snapshot())
        check(merged.members.count == 4 && merged.assignments.count == 2, "independent roster shows zero-assignment adults")
        let week = try WeeklyTasksWeek(containing: HouseholdHubDate.logical(monday, timezone: "America/Los_Angeles"), timezone: "America/Los_Angeles")
        let scope = WeeklyTasksScope(homeID: home, userID: principal.userID, homeGeneration: UUID(), accountGeneration: UUID(), timezone: "America/Los_Angeles", role: HouseholdHubPrincipal.role)
        let rows = WeeklyTasksProjection.rows(merged, scope: scope, week: week)
        check(rows.count == 2 && Set(rows.map(\.id.userID)) == [child, sibling], "composite sibling assignment identity")
        check(rows.first(where: { $0.member.id == child })?.member.name == "First Child", "authorized roster replaces legacy board name")
        var choreObject = try JSONSerialization.jsonObject(with: board()) as! [String: Any]
        var choreAssignments = choreObject["assignments"] as! [[String: Any]]
        for index in choreAssignments.indices { choreAssignments[index]["item_type"] = "chore" }
        choreObject["assignments"] = choreAssignments
        let chores = try JSONDecoder().decode(HouseholdHubWeek.self, from: json(choreObject))
        let choreSnapshot = try roster.merging(chores.snapshot())
        check(WeeklyTasksProjection.rows(choreSnapshot, scope: scope, week: week).count == 2, "restricted roster preserves both sibling chore assignments")
        let personalScope = WeeklyTasksScope(homeID: home, userID: actor, homeGeneration: UUID(), accountGeneration: UUID(), timezone: scope.timezone, role: "authenticated")
        check(WeeklyTasksProjection.rows(choreSnapshot, scope: personalScope, week: week).isEmpty, "separate personal Weekly Tasks projection remains task-only")
        let noPeople = HouseholdHubFamilyRoster(contract_version: 1, home_id: home, members: [])
        do { _ = try noPeople.merging(b.snapshot()); preconditionFailure("unknown beneficiary accepted") } catch { checks += 1 }

        let store = HubMemoryStore()
        store.record = .init(principal: principal, homeID: home, token: .init(value: "synthetic-capability"), issuedAt: now, expiresAt: now.addingTimeInterval(3600))
        let transport = HubFixtureTransport()
        transport.handler = { request in
            switch request { case .week: return board(); case .familyMembers: return rosterData; default: throw HouseholdHubError.denied }
        }
        let hub = HouseholdHubController(transport: transport, store: store, now: { now })
        try hub.bind(principal, generation: scope.accountGeneration)
        try await hub.bootstrap()
        _ = try await hub.load(scope: scope, week: week)
        check(hub.familyMembers.count == 4, "actual controller loads independent scoped roster")
        hub.selectFamilyMember(child); _ = try await hub.load(scope: scope, week: week)
        check(hub.selectedFamilyMemberID == child, "selection survives safe board refresh")
        hub.selectFamilyMember(UUID()); check(hub.selectedFamilyMemberID == child, "unknown person cannot be selected")
        var delayed: CheckedContinuation<Data, Never>?
        transport.handler = { request in
            if case .familyMembers = request { return await withCheckedContinuation { delayed = $0 } }
            return board()
        }
        let pending = Task { try await hub.load(scope: scope, week: week) }
        while delayed == nil { await Task.yield() }
        hub.background(); delayed?.resume(returning: rosterData)
        do { _ = try await pending.value; preconditionFailure("late private roster published") } catch { checks += 1 }
        check(hub.familyMembers.isEmpty && hub.selectedFamilyMemberID == nil, "background clears private roster/selection and rejects stale async response")
        try hub.bind(principal, generation: UUID())
        transport.handler = { _ in throw HouseholdHubError.denied }
        do { try await hub.bootstrap(); preconditionFailure("revoked capability accepted") } catch { checks += 1 }
        check(hub.familyMembers.isEmpty && hub.homeID == nil, "server denial clears scoped authority")
        print("PASS: \(checks) Family Members production DTO, roster, identity, image and lifecycle assertions")
    }
}
