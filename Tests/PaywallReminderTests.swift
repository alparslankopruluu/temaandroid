import UserNotifications
import XCTest
@testable import ScreenMotion

final class PaywallReminderTests: XCTestCase {
    func testReminderFiresOneDayBeforeTheTrialEnds() throws {
        let purchase = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let fire = try XCTUnwrap(TrialReminder.fireDate(purchasedAt: purchase, trialDays: 3))
        XCTAssertEqual(fire.timeIntervalSince(purchase), 2 * 86_400)
        let week = try XCTUnwrap(TrialReminder.fireDate(purchasedAt: purchase, trialDays: 7))
        XCTAssertEqual(week.timeIntervalSince(purchase), 6 * 86_400)
    }

    func testNoReminderForTrialsTooShortToWarnAhead() {
        let purchase = Date(timeIntervalSinceReferenceDate: 800_000_000)
        XCTAssertNil(TrialReminder.fireDate(purchasedAt: purchase, trialDays: 1))
        XCTAssertNil(TrialReminder.fireDate(purchasedAt: purchase, trialDays: 0))
    }

    func testReminderStepHiddenOnlyWhenNotificationsAreDenied() {
        XCTAssertTrue(TrialReminder.showsStep(authorization: .notDetermined, trialDays: 3))
        XCTAssertTrue(TrialReminder.showsStep(authorization: .provisional, trialDays: 3))
        XCTAssertTrue(TrialReminder.showsStep(authorization: .authorized, trialDays: 3))
        XCTAssertFalse(TrialReminder.showsStep(authorization: .denied, trialDays: 3))
        XCTAssertFalse(TrialReminder.showsStep(authorization: .authorized, trialDays: 1))
    }

    func testProvisionalStatusStillAllowsTheFullNotificationQuestion() {
        XCTAssertTrue(PushService.canAskForFullAuthorization(.notDetermined))
        XCTAssertTrue(PushService.canAskForFullAuthorization(.provisional))
        XCTAssertFalse(PushService.canAskForFullAuthorization(.authorized))
        XCTAssertFalse(PushService.canAskForFullAuthorization(.denied))
    }

    func testShowcaseShrinksOnShortScreensAndLargeText() {
        XCTAssertEqual(PaywallLayout.showcaseHeight(viewport: 0, accessibilityText: false), 300)
        XCTAssertEqual(PaywallLayout.showcaseHeight(viewport: 900, accessibilityText: false), 300)
        XCTAssertEqual(PaywallLayout.showcaseHeight(viewport: 600, accessibilityText: false), 264, accuracy: 0.5)
        XCTAssertEqual(PaywallLayout.showcaseHeight(viewport: 300, accessibilityText: false), 170)
        XCTAssertEqual(PaywallLayout.showcaseHeight(viewport: 900, accessibilityText: true), 225)
        XCTAssertEqual(PaywallLayout.showcaseHeight(viewport: 300, accessibilityText: true), 150)
    }

    func testCoveredScenesPauseOnlyUnderADeeperLayer() {
        XCTAssertFalse(ScenePlayback.covered(depth: 0, layers: [:]))
        XCTAssertTrue(ScenePlayback.covered(depth: 0, layers: [1: 1]))
        XCTAssertFalse(ScenePlayback.covered(depth: 1, layers: [1: 1]))
        XCTAssertFalse(ScenePlayback.covered(depth: 0, layers: [1: 0]))
        XCTAssertTrue(ScenePlayback.covered(depth: 1, layers: [1: 1, 2: 1]))
    }

    func testLifetimeIsPreselectedUnlessTheOfferingNamesAnotherPlan() {
        let all: [PaywallPlan] = [.yearly, .monthly, .lifetime]
        XCTAssertEqual(PaywallPlan.preselected(requested: nil, available: all), .lifetime)
        XCTAssertEqual(PaywallPlan.preselected(requested: "yearly", available: all), .yearly)
        XCTAssertEqual(PaywallPlan.preselected(requested: "Monthly", available: all), .monthly)
        XCTAssertEqual(PaywallPlan.preselected(requested: "weekly", available: all), .lifetime)
        XCTAssertEqual(PaywallPlan.preselected(requested: "lifetime", available: [.yearly, .monthly]), .yearly)
        XCTAssertEqual(PaywallPlan.preselected(requested: nil, available: [.monthly]), .monthly)
        XCTAssertNil(PaywallPlan.preselected(requested: nil, available: []))
    }

    func testOnlyFullAuthorizationRegistersForRemotePushes() {
        XCTAssertTrue(PushService.allowsRemoteRegistration(.authorized))
        XCTAssertFalse(PushService.allowsRemoteRegistration(.provisional))
        XCTAssertFalse(PushService.allowsRemoteRegistration(.notDetermined))
        XCTAssertFalse(PushService.allowsRemoteRegistration(.denied))
        XCTAssertFalse(PushService.allowsRemoteRegistration(.ephemeral))
    }

    func testStaleReminderIsRemovedOnlyAfterEntitlementsLoad() {
        XCTAssertTrue(TrialReminder.shouldRemove(isPro: false, entitlementsLoaded: true))
        XCTAssertFalse(TrialReminder.shouldRemove(isPro: true, entitlementsLoaded: true))
        XCTAssertFalse(TrialReminder.shouldRemove(isPro: false, entitlementsLoaded: false))
    }
}
