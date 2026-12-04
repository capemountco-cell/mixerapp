import Foundation
import UserNotifications

/// Local notifications for team recipe changes. The app checks the team feed on launch, when it comes
/// to the foreground, every 30 seconds while open, and during background app refresh. Each new change
/// by a teammate becomes a notification.
enum Notifier {
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func post(change: RecipeChange, by member: Member?) {
        let content = UNMutableNotificationContent()
        let who = member.map { "\($0.avatarEmoji) \($0.displayName)" } ?? "Your team"
        switch change.kind {
        case .added: content.title = "\(who) added \(change.recipeName)"
        case .edited: content.title = "\(who) updated \(change.recipeName)"
        case .deleted: content.title = "\(who) removed \(change.recipeName)"
        case .photo: content.title = "\(who): \(change.recipeName)"
        }
        content.body = change.kind == .added ? "New on the menu. Tap to learn the spec." : change.summary
        content.sound = .default
        content.threadIdentifier = "team-changes"
        content.userInfo = ["recipeId": change.recipeId.uuidString, "changeId": change.id]
        let request = UNNotificationRequest(identifier: "change-\(change.id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    static func setBadge(_ n: Int) {
        UNUserNotificationCenter.current().setBadgeCount(n)
    }
}
