import Foundation
import ManagedSettings
import UserNotifications

/// Buttons on the block screen. "Talk to the guard" opens the app.
final class ShieldButtons: ShieldActionDelegate {
    private func answer(_ action: ShieldAction, asked: Data?, _ done: @escaping (ShieldActionResponse) -> Void) {
        guard action == .primaryButtonPressed else { done(.close); return }
        Shared.askedFor = asked
        if #available(iOS 26.5, *) { done(.openParentalControlsApp); return }
        // Older iOS can't open the app from here, so send a notification to tap.
        let n = UNMutableNotificationContent()
        n.title = "The guard is waiting"
        n.body = "Tap here and tell him why."
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ask", content: n, trigger: nil)) { _ in done(.none) }
    }
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        answer(action, asked: try? JSONEncoder().encode(application), completionHandler)
    }
    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        answer(action, asked: try? JSONEncoder().encode(category), completionHandler)
    }
    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        answer(action, asked: try? JSONEncoder().encode(webDomain), completionHandler)
    }
}
