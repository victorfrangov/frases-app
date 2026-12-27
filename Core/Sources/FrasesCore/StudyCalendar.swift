import Foundation

/// Numbers the days you study on. A day turns over at 4 a.m., as in Anki, so studying
/// past midnight still counts as the same evening.
public struct StudyCalendar: Sendable {
    static let rolloverHour = 4
    private let calendar: Calendar
    private let firstDay: Date

    public init(timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
        firstDay = calendar.date(from: DateComponents(year: 2001, month: 1, day: 1))!
    }

    public func day(of date: Date) -> Int {
        let day = calendar.dateComponents([.day], from: firstDay, to: calendar.startOfDay(for: date)).day!
        return calendar.component(.hour, from: date) < Self.rolloverHour ? day - 1 : day
    }

    /// Noon on that day, which is safely inside it whatever the clocks do.
    public func date(of day: Int) -> Date {
        let midnight = calendar.date(byAdding: .day, value: day, to: firstDay)!
        return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: midnight)!
    }
}
