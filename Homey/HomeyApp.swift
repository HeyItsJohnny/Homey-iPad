//
//  HomeyApp.swift
//  Homey
//
//  Created by Johnny Laroco on 7/21/26.
//

import Auth
import EventKit
import SwiftUI
import SwiftData

@main
struct HomeyApp: App {
    @StateObject private var deviceUnlock: DeviceUnlockService
    @StateObject private var authenticationService: AuthenticationService
    @StateObject private var passwordRecovery = PasswordRecoveryService(auth: SupabasePasswordRecoveryAuth())
    @StateObject private var homeService = HomeService()
    @StateObject private var calendarOAuth: GoogleCalendarOAuthCoordinator
    @StateObject private var appleCalendars = AppleCalendarLibrary.shared
    @StateObject private var googleCalendars = GoogleCalendarStore.shared
    @Environment(\.scenePhase) private var scenePhase
    private let calendarBrowser: GoogleCalendarWebSession

    init() {
        let browser = GoogleCalendarWebSession()
        calendarBrowser = browser
        let calendarOAuth = GoogleCalendarOAuthCoordinator(backend: SupabaseGoogleCalendarBackend(), browser: browser)
        calendarOAuth.onConnected = { await GoogleCalendarStore.shared.refresh(discover: true) }
        _calendarOAuth = StateObject(wrappedValue: calendarOAuth)
        AppleCalendarLibrary.shared.observe(changes: .EKEventStoreChanged,
            foreground: UIApplication.willEnterForegroundNotification, background: UIApplication.didEnterBackgroundNotification)
        let deviceUnlock = DeviceUnlockService()
        _deviceUnlock = StateObject(wrappedValue: deviceUnlock)
        _authenticationService = StateObject(wrappedValue: AuthenticationService(deviceUnlock: deviceUnlock))
    }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    private var calendarOAuthUserID: UUID? {
        authenticationService.authenticationState == .authenticated && authenticationService.householdHubPrincipal == nil
            ? authenticationService.session?.user.id : nil
    }

    private func configureGoogleCalendars() {
        googleCalendars.configure(user: calendarOAuthUserID, home: homeService.selectedHomeID,
                                  timezone: homeService.selectedHome()?.timezone)
    }

    private func configureAppleCalendars() {
        appleCalendars.configure(user: deviceUnlock.isLocked ? nil : calendarOAuthUserID,
                                 home: homeService.selectedHomeID)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(HomeyTheme.primary)
                .foregroundStyle(HomeyTheme.textPrimary)
                .preferredColorScheme(.light)
                .environmentObject(authenticationService)
                .environmentObject(deviceUnlock)
                .environmentObject(homeService)
                .environmentObject(passwordRecovery)
                .environmentObject(calendarOAuth)
                .environmentObject(googleCalendars)
                .environmentObject(appleCalendars)
                .background(GoogleCalendarWindowReader(browser: calendarBrowser).frame(width: 0, height: 0))
                .onChange(of: homeService.selectedHomeID) { configureGoogleCalendars(); configureAppleCalendars() }
                .onChange(of: deviceUnlock.isLocked) { configureAppleCalendars() }
                .onChange(of: homeService.selectedHome()?.timezone) { configureGoogleCalendars() }
                .onChange(of: scenePhase) { _, phase in
                    googleCalendars.setForeground(phase == .active)
                }
                .onChange(of: calendarOAuthUserID, initial: true) {
                    calendarOAuth.setAuthenticatedUser(calendarOAuthUserID)
                    configureGoogleCalendars()
                    configureAppleCalendars()
                }
                .onOpenURL { url in
                    if NativeGoogleSignIn.handle(url) {
                        return
                    } else if GoogleCalendarOAuth.isCallback(url) {
                        calendarOAuth.handle(url, authenticatedUser: { calendarOAuthUserID })
                    } else if PasswordRecovery.isCallback(url) {
                        Task { await passwordRecovery.handle(url) }
                    } else if EmailVerification.isCallback(url) {
                        Task { await authenticationService.handleEmailVerification(url) }
                    }
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
