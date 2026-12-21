import Auth
import SwiftUI

/// Restricted Release root, entered only after verified Auth-hook/enrollment readiness.
/// It does not initialize HomeService, fetch profiles or use personal dashboard APIs.
@MainActor struct HouseholdHubRootView: View {
    let principal: HouseholdHubPrincipal
    let accountGeneration: UUID
    @EnvironmentObject private var authentication: AuthenticationService
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var hub: HouseholdHubController
    @StateObject private var weekly: WeeklyTasksModel
    @State private var code = ""
    @State private var showsParentApprovals = false
    init(principal: HouseholdHubPrincipal, accountGeneration: UUID) {
        self.principal = principal; self.accountGeneration = accountGeneration
        let hub = HouseholdHubController(transport: SupabaseHouseholdHubTransport(),
            store: HouseholdHubKeychainStore(project: principal.project))
        _hub = StateObject(wrappedValue: hub)
        _weekly = StateObject(wrappedValue: WeeklyTasksModel(reader: hub))
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Weekly Tasks").font(.largeTitle.bold())
                    if FamilyMembersActivation.backendInstalled && hub.enrollment == .enrolled {
                        Text("Family Members").font(.title2.bold())
                        ScrollView(.horizontal) {
                            HStack {
                                Button("All Family Members") { hub.selectFamilyMember(nil) }.buttonStyle(.bordered)
                                ForEach(hub.familyMembers) { member in
                                    Button { hub.selectFamilyMember(member.id) } label: {
                                        VStack {
                                            if let data = member.avatarData, let image = FamilyMemberPhoto.preview(data) {
                                                Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(Circle())
                                            } else {
                                                Text(member.initials).frame(width: 44, height: 44).background(HomeyTheme.primarySoft, in: Circle())
                                            }
                                            Text(member.display_name).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }.buttonStyle(.bordered).accessibilityAddTraits(hub.selectedFamilyMemberID == member.id ? .isSelected : [])
                                }
                            }
                        }.privacySensitive()
                    }
                    if hub.enrollment == .enrolled {
                        Button { showsParentApprovals = true } label: {
                            Label("Pending Approvals", systemImage: "checkmark.shield")
                        }
                        .buttonStyle(.bordered).tint(HomeyTheme.primary).frame(minHeight: 44)
                        .disabled(!RestrictedApprovalActivation.available)
                        .accessibilityHint("Enter your parent PIN to review submitted work.")
                        Text("\(weekly.rows.filter { $0.status == .awaitingApproval }.count) task assignments awaiting approval this week")
                            .font(.footnote).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    if hub.enrollment == .enrolled, let week = weekly.week {
                        HStack {
                            Button("Previous week") { Task { await weekly.moveWeek(-1) } }
                            Spacer()
                            Button("Today") { Task { await weekly.showToday() } }
                            Spacer()
                            Button("Next week") { Task { await weekly.moveWeek(1) } }
                        }.buttonStyle(.bordered).frame(minHeight: 44)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))]) {
                            ForEach(week.days, id: \.self) { day in
                                Button {
                                    weekly.selectDay(day)
                                } label: {
                                    VStack {
                                        Text(week.text(day, template: "EEEMMMd"))
                                        if week.isToday(day, now: weekly.currentTime) { Text("Today").font(.caption) }
                                    }.frame(maxWidth: .infinity, minHeight: 52)
                                }
                                .buttonStyle(.bordered).tint(week.isSelected(day) ? HomeyTheme.primary : HomeyTheme.textSecondary)
                                .accessibilityLabel(week.text(day, template: "EEEEyMMMMd"))
                                .accessibilityAddTraits(week.isSelected(day) ? .isSelected : [])
                            }
                        }
                        if !weekly.isLoading && weekly.errorMessage == nil && hub.message == nil && weekly.rows.isEmpty {
                            Text("No tasks this week.").foregroundStyle(HomeyTheme.textSecondary)
                        }
                        ForEach(weekly.members.filter { hub.selectedFamilyMemberID == nil || $0.id == hub.selectedFamilyMemberID }) { member in
                            VStack(alignment: .leading, spacing: 16) {
                                Text(member.name).font(.title2.bold())
                                if !weekly.isLoading && weekly.selectedRows(for: member).isEmpty {
                                    Text("No tasks for this day.").foregroundStyle(HomeyTheme.textSecondary)
                                }
                                ForEach(weekly.selectedRows(for: member)) { row in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(alignment: .top, spacing: 14) {
                                            TaskIconTile(key: row.occurrence.iconKey, size: 72).accessibilityHidden(true)
                                            Text(row.occurrence.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                                        }
                                        Text(row.statusTitle)
                                        Text("\(row.occurrence.points) points")
                                        if row.occurrence.requiresApproval { Text("Points after parent approval").font(.footnote) }
                                        if row.occurrence.requiresPhoto { Label("Photo required", systemImage: "camera") }
                                        Button(hub.processing.contains(row.id) ? "Completing…" : "Complete") {
                                            Task { await hub.complete(row.id); await connect() }
                                        }
                                        .disabled(!HouseholdHubActivation.completionEnabled || row.occurrence.requiresPhoto ||
                                            hub.processing.contains(row.id) || hub.uncertain.contains(row.id) ||
                                            ![ChoreAssigneeStatus.assigned, .inProgress, .needsRedo].contains(row.status))
                                    }
                                }
                            }
                            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                            .background(HomeyTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.card))
                        }
                        Text(RestrictedApprovalActivation.available ? "Use Pending Approvals to review submitted work with your parent PIN." : "Parent approvals are not available on this iPad yet.")
                            .foregroundStyle(HomeyTheme.textSecondary)
                    } else if hub.enrollment == .enrolled {
                        Text("Household authorization is stored securely. Weekly Tasks are not available yet.")
                            .foregroundStyle(HomeyTheme.textSecondary)
                    } else {
                        Text("On iPhone, open Household Devices → Authorize Device. Enter the separate household authorization code here. Scanning the setup QR signs in this device; it does not authorize task completion.")
                        SecureField("Household authorization code", text: $code)
                            .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .disabled(!HouseholdHubActivation.enrollmentEnabled)
                        Button("Authorize Household Device") {
                            let submitted = code; code = ""
                            Task { try? hub.bind(principal, generation: accountGeneration, expectedHome: authentication.householdHubExpectedHomeID); await hub.claim(code: submitted, expectedHome: authentication.householdHubExpectedHomeID); await connect() }
                        }.disabled(!HouseholdHubActivation.authHookVerified || !HouseholdHubActivation.enrollmentEnabled || hub.busy || code.isEmpty)
                    }
                    if weekly.isLoading || hub.busy { ProgressView("Loading household tasks…") }
                    if let message = hub.message ?? weekly.errorMessage { Text(message).foregroundStyle(HomeyTheme.danger) }
                    if !HouseholdHubActivation.enrollmentEnabled { Text("Household hub setup is not available yet.").font(.headline) }
                    Button("Sign Out") { hub.revokeAndForget(); weekly.invalidate(); Task { await authentication.signOut(scope: .local) } }
                }.padding(24).frame(maxWidth: 1180).frame(maxWidth: .infinity)
            }
            .background(HomeyTheme.backgroundPrimary)
            .sheet(isPresented: $showsParentApprovals) {
                if RestrictedApprovalActivation.available, let home = hub.homeID {
                    let context = RestrictedApprovalContext(principal: principal, homeID: home,
                        accountGeneration: accountGeneration, enrollmentGeneration: hub.enrollmentGeneration)
                    RestrictedApprovalView(context: context) { scope in
                        guard hub.homeID == scope.homeID, hub.enrollmentGeneration == scope.enrollmentGeneration,
                              principal.sameSession(as: scope.principal), accountGeneration == scope.accountGeneration else { return }
                        await weekly.refresh()
                    }.id(context)
                }
            }
            .refreshable { await connect() }
            .task(id: "\(accountGeneration).\(principal.sessionID).\(principal.authExpiresAt)") { await connect() }
            .onChange(of: scenePhase) { _, phase in
                code = ""; showsParentApprovals = false
                if phase == .active { Task { await connect() } }
                else { hub.background(); weekly.invalidate() }
            }
            .onChange(of: hub.enrollment) { _, state in if state != .enrolled { showsParentApprovals = false; weekly.invalidate() } }
            .onDisappear { code = ""; showsParentApprovals = false; hub.forget(); weekly.invalidate() }
        }
    }
    private func connect() async {
        guard HouseholdHubActivation.authHookVerified, HouseholdHubActivation.enrollmentEnabled else { return }
        do {
            try hub.bind(principal, generation: accountGeneration, expectedHome: authentication.householdHubExpectedHomeID)
            guard hub.enrollment == .enrolled else { weekly.invalidate(); return }
            guard HouseholdHubActivation.boardReadsEnabled else { return }
            try await hub.bootstrap()
            guard let home = hub.homeID, let timezone = hub.timezone else { return }
            await weekly.configure(.init(homeID: home, userID: principal.userID, homeGeneration: accountGeneration,
                accountGeneration: accountGeneration, timezone: timezone, role: HouseholdHubPrincipal.role))
        } catch { weekly.invalidate() }
    }
}
