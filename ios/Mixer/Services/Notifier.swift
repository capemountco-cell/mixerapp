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

    static func postLeaguePass(name: String, emoji: String, theirXP: Int, myXP: Int) {
        let content = UNMutableNotificationContent()
        content.title = "\(emoji) \(name) just passed you in the league"
        content.body = "They're on \(theirXP) XP this week, you're on \(myXP). One lesson could win it back."
        content.sound = .default
        content.threadIdentifier = "league"
        content.userInfo = ["tab": "league"]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "league-\(name)-\(theirXP)", content: content, trigger: nil))
    }

    /// One evening nudge to protect the streak. Moves to tomorrow once today's lesson is done.
    static func scheduleStreakReminder(streak: Int, doneToday: Bool, goal: Int, now: Date = Date(), calendar: Calendar = .current) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["streak-reminder"])
        let today = calendar.startOfDay(for: now)
        var fire = calendar.date(byAdding: .hour, value: 19, to: today) ?? now
        if doneToday || fire <= now {
            let late = calendar.date(byAdding: .hour, value: 22, to: today) ?? now
            if !doneToday && late > now { fire = late } else { fire = calendar.date(byAdding: .day, value: 1, to: fire) ?? fire }
        }
        let content = UNMutableNotificationContent()
        if streak > 0 {
            content.title = "🔥 Keep your \(streak)-day streak alive"
            content.body = "A two-minute lesson keeps it lit. Your goal is \(goal) XP."
        } else {
            content.title = "🍸 Time for a quick lesson?"
            content.body = "Learn a spec before your shift and start a streak."
        }
        content.sound = .default
        content.threadIdentifier = "streak"
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: "streak-reminder", content: content, trigger: trigger))
    }

    static func setBadge(_ n: Int) {
        UNUserNotificationCenter.current().setBadgeCount(n)
    }
}
