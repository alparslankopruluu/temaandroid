import Foundation

enum PaywallMath {
    /// Yearly savings against twelve months of the monthly plan, rounded down so the claim is never overstated;
    /// nil below 10 %, where a badge would read as noise.
    static func yearlySavingsPercent(yearly: Decimal, monthly: Decimal) -> Int? {
        guard monthly > 0, yearly > 0 else { return nil }
        var ratio = (1 - yearly / (monthly * 12)) * 100
        var floored = Decimal()
        NSDecimalRound(&floored, &ratio, 0, .down)
        let percent = NSDecimalNumber(decimal: floored).intValue
        return percent >= 10 ? percent : nil
    }
}
