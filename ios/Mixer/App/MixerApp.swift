import BackgroundTasks
import SwiftUI
import UserNotifications

extension AppStore {
    static let shared = AppStore()
}

@main
struct MixerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.accent)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.refreshGame()
                store.startPolling()
            case .background:
                store.stopPolling()
                store.saveNow()
                AppDelegate.scheduleRefresh()
            default:
                break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    nonisolated static let refreshID = "com.capemount.mixer.refresh"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshID, using: nil) { @Sendable task in
            Self.handleRefresh(task)
        }
        return true
    }

    nonisolated static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Background app refresh: pull team changes and post notifications for anything new.
    nonisolated private static func handleRefresh(_ task: BGTask) {
        scheduleRefresh()
        let work = Task { @MainActor in
            await AppStore.shared.sync()
            AppStore.shared.saveNow()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { work.cancel() }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if let idString = info["recipeId"] as? String, let id = UUID(uuidString: idString) {
            await MainActor.run { AppStore.shared.openRecipeID = id }
        } else if info["tab"] as? String == "league" {
            await MainActor.run { AppStore.shared.openTab = .league }
        } else if response.notification.request.identifier == "streak-reminder" {
            await MainActor.run { AppStore.shared.openTab = .learn }
        }
    }
}
