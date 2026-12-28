import Foundation
import UserNotifications

/// The morning message. iOS won't let an app open itself, so this is what brings people to the guard;
/// the locked apps stay locked until they've told him about their day.
enum Checkin {
    static let id = "checkin", backupHour = 9
    static func note() -> UNMutableNotificationContent {
        let n = UNMutableNotificationContent()
        n.title = "What\u{2019}s on today?"; n.body = "Everything stays locked until you tell me."; n.sound = .default
        return n
    }
    static func allow() async { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    /// They've checked in: clear today's message, and set a 9 a.m. one for tomorrow in case iOS misses the first pickup.
    static func done(now: Date = .now) {
        let c = UNUserNotificationCenter.current()
        c.removeDeliveredNotifications(withIdentifiers: [id])
        c.add(UNNotificationRequest(identifier: id, content: note(), trigger: UNCalendarNotificationTrigger(dateMatching: backup(after: now), repeats: false)))
    }
    static func backup(after now: Date, calendar: Calendar = .current) -> DateComponents {
        let today = calendar.startOfDay(for: now.addingTimeInterval(-Double(Day.startHour) * 3600))
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: calendar.date(bySettingHour: backupHour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: 1, to: today)!)!)
    }
    /// First use of the phone today. Replaces the 9 a.m. message, so only one ever shows.
    static func firstPickup(_ s: LockState, now: Date = .now) {
        guard !s.hasCheckedIn(now: now) else { return }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: note(), trigger: nil))
    }
}
