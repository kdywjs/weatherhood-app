import SwiftUI

@main
struct WeatherhoodApp: App {
    @UIApplicationDelegateAdaptor(WeatherPushDelegate.self) private var delegate
    @StateObject private var alerts = WeatherNotifications.shared
    @Environment(\.scenePhase) private var phase

    init() {
        WeatherhoodTypography.registerFonts()
        // Retired prototype setting; does not affect the iOS accessibility preference.
        UserDefaults.standard.removeObject(forKey: "profile.reduceMotion")
    }
    var body: some Scene {
        WindowGroup {
            Group {
                if let route = alerts.route {
                    WeatherAlertDestination(route: route) { alerts.route = nil }.id(route.id)
                } else {
                    ContentView()
                }
            }
            .environmentObject(alerts)
            .font(WeatherhoodTypography.font())
            .onChange(of: phase, initial: true) { _, phase in
                if phase == .active { Task { await alerts.handleAppActivation() } }
            }
        }
    }
}
