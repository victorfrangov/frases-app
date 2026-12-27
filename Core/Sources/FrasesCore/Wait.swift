import Foundation

enum Wait {
    static func text(_ due: Due, now: Date, today: Int) -> String {
        switch due {
        case .time(let date):
            let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
            return minutes < 1 ? "now" : "\(minutes) min"
        case .day(let day):
            let days = day - today
            switch days {
            case ..<1: return "today"
            case 1: return "1 day"
            case ..<31: return "\(days) days"
            case ..<365: return count(Double(days) / 30.44, "month")
            default: return count(Double(days) / 365.25, "year")
            }
        }
    }

    /// One decimal place below ten: "2.3 months", "1 year", "11 months".
    private static func count(_ value: Double, _ unit: String) -> String {
        let number = value < 9.95 ? (value * 10).rounded() / 10 : value.rounded()
        let text = number == number.rounded() ? String(Int(number)) : String(number)
        return "\(text) \(unit)\(text == "1" ? "" : "s")"
    }
}
