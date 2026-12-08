import SwiftUI

@main
struct WeatherhoodApp: App {
    @UIApplicationDelegateAdaptor(WeatherPushDelegate.self) private var delegate
    @StateObject private var alerts = WeatherNotifications.shared
    @Environment(\.scenePhase) private var phase
    @State private var launchPermissionsResolved = false
    @AppStorage("permissions.startupLocationCompleted") private var didRequestStartupLocation = false

    init() {
        WeatherhoodTypography.registerFonts()
        // Retired prototype setting; does not affect the iOS accessibility preference.
        UserDefaults.standard.removeObject(forKey: "profile.reduceMotion")
    }
    var body: some Scene {
        WindowGroup {
            ContentView(launchPermissionsResolved: launchPermissionsResolved)
                .id(alerts.homePresentationID)
                .environmentObject(alerts)
                .font(WeatherhoodTypography.font())
                .onChange(of: phase, initial: true) { _, phase in
                    guard phase == .active else { return }
                    Task {
                        if !didRequestStartupLocation {
                            _ = await CurrentLocationPermission.shared.requestIfNeeded()
                            didRequestStartupLocation = true
                        }
                        // Dismissing a system prompt can reactivate the scene. Continue
                        // here or on that activation, never while another prompt is up.
                        guard UIApplication.shared.applicationState == .active else { return }
                        if !launchPermissionsResolved {
                            _ = try? await alerts.requestAuthorizationIfNeeded()
                            launchPermissionsResolved = true
                        }
                        await alerts.handleAppActivation()
                    }
                }
        }
    }
}
