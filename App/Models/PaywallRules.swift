import Foundation

/// Sizes that depend on the screen, kept out of the view body.
enum PaywallLayout {
    /// The phone fan's height on regular phones.
    static let showcaseFullHeight: CGFloat = 300

    /// The phone fan takes at most 44 % of the visible height (300 pt on regular phones), and 75 % of that at
    /// accessibility text sizes, so the title and first benefits still show above the pinned button.
    static func showcaseHeight(viewport: CGFloat, accessibilityText: Bool) -> CGFloat {
        guard viewport > 0 else { return showcaseFullHeight }
        let fitted = min(showcaseFullHeight, max(170, viewport * 0.44))
        return accessibilityText ? max(150, fitted * 0.75) : fitted
    }
}

/// The plans the paywall can preselect, named as the offering metadata names them.
enum PaywallPlan: String, CaseIterable {
    case yearly, monthly, lifetime
    static let metadataKey = "default_plan"

    /// The offering's `default_plan` when it names a plan on offer; otherwise Lifetime, then Yearly, then the
    /// first plan shown. Nil only when no known plan is on offer (the caller then takes the first package).
    static func preselected(requested: String?, available: [PaywallPlan]) -> PaywallPlan? {
        if let requested, let plan = PaywallPlan(rawValue: requested.lowercased()), available.contains(plan) { return plan }
        return [.lifetime, .yearly].first(where: available.contains) ?? available.first
    }
}
