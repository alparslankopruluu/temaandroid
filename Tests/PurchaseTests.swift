import XCTest
import StoreKit
import StoreKitTest
@testable import ScreenMotion

final class PurchaseTests: XCTestCase {
    @MainActor func testLocalSubscriptionUnlocksAndRefundRevokesPro() async throws {
        let session = try SKTestSession(configurationFileNamed: "Products")
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        let purchases = PurchasesService()
        await purchases.load()
        XCTAssertTrue(purchases.offeringAvailable)
        try await purchases.syncTransactions()
        XCTAssertFalse(purchases.isPro)
        do {
            _ = try await session.buyProduct(identifier: "com.screenmotion.pro.monthly")
        } catch StoreKitError.notEntitled where Self.isIOS265Simulator {
            // Only iOS 26.5 simulators: the app's StoreKit reports `client-environment-type=Sandbox` and ignores the
            // local test session, so no test purchase can be made there. Everywhere else this must pass.
            throw XCTSkip("StoreKitTest local session is not honored on iOS 26.5 simulators (StoreKit runs in Sandbox).")
        }
        for _ in 0..<10 where !purchases.isPro {
            try await Task.sleep(for: .milliseconds(200))
            try await purchases.syncTransactions()
        }
        XCTAssertTrue(purchases.isPro)
        try session.expireSubscription(productIdentifier: "com.screenmotion.pro.monthly")
        for _ in 0..<10 where purchases.isPro {
            try await Task.sleep(for: .milliseconds(200))
            try await purchases.syncTransactions()
        }
        XCTAssertFalse(purchases.isPro)
    }

    private static var isIOS265Simulator: Bool {
#if targetEnvironment(simulator)
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return version.majorVersion == 26 && version.minorVersion == 5
#else
        return false
#endif
    }
}
