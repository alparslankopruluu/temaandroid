import Foundation
import UserNotifications

/// Rules for the reminder sent the day before a free trial ends. Pure, so they are unit tested.
enum TrialReminder {
    static let identifier = "trial-ends-reminder"

    /// 24 hours before the trial ends; nil when the trial is too short for a reminder to land after the purchase.
    static func fireDate(purchasedAt purchase: Date, trialDays: Int) -> Date? {
        guard trialDays >= 2 else { return nil }
        return purchase.addingTimeInterval(TimeInterval(trialDays - 1) * 86_400)
    }

    /// Remove the reminder only once entitlements have loaded and show no Pro, never on the not-yet-loaded launch state.
    static func shouldRemove(isPro: Bool, entitlementsLoaded: Bool) -> Bool {
        entitlementsLoaded && !isPro
    }

    /// The paywall promises a reminder only when one can actually be delivered.
    static func showsStep(authorization: UNAuthorizationStatus, trialDays: Int) -> Bool {
        authorization != .denied && fireDate(purchasedAt: .now, trialDays: trialDays) != nil
    }
}

/// Schedules the single local reminder after a purchase that starts a free trial. Authorization is provisional,
/// so no prompt interrupts the purchase; the notification arrives quietly in Notification Center.
@MainActor final class TrialReminderService {
    static let shared = TrialReminderService()
    private let center = UNUserNotificationCenter.current()

    private init() {}

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func scheduleAfterTrialPurchase(trialDays: Int, purchasedAt purchase: Date = .now) async {
        guard let fireDate = TrialReminder.fireDate(purchasedAt: purchase, trialDays: trialDays) else { return }
        var status = await authorizationStatus()
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge, .provisional])
            status = await authorizationStatus()
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let content = UNMutableNotificationContent()
        // Localized when delivered, in the language the device uses then.
        content.title = NSString.localizedUserNotificationString(forKey: "trial.reminder.title", arguments: nil)
        content.body = NSString.localizedUserNotificationString(forKey: "trial.reminder.body", arguments: nil)
        let interval = max(60, fireDate.timeIntervalSince(.now))
        let request = UNNotificationRequest(identifier: TrialReminder.identifier, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
        do {
            try await center.add(request)
            AppTelemetry.log(.trialReminderScheduled, ["trial_days": String(trialDays)])
        } catch {
            AppTelemetry.record(.trialReminder, underlying: error)
        }
        // Deliberately no PushService refresh: provisional status must not register for remote pushes.
    }

    /// A trial that lapsed or was refunded must not leave a "your trial ends tomorrow" notification behind.
    func removePendingReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [TrialReminder.identifier])
    }
}
