import Foundation
import Testing
@testable import FrasesCore

struct StudyCalendarTests {
    private func date(_ text: String, _ zone: TimeZone) throws -> Date {
        try Date(text, strategy: Date.ParseStrategy(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: zone))
    }

    @Test func theDayTurnsOverAtFour() throws {
        let zone = TimeZone(identifier: "Europe/Madrid")!
        let calendar = StudyCalendar(timeZone: zone)
        let evening = calendar.day(of: try date("2027-01-10 22:00", zone))
        #expect(calendar.day(of: try date("2027-01-11 00:30", zone)) == evening)
        #expect(calendar.day(of: try date("2027-01-11 03:59", zone)) == evening)
        #expect(calendar.day(of: try date("2027-01-11 04:00", zone)) == evening + 1)
    }

    /// Clocks that skip or repeat an hour, sometimes at midnight, must not skip or repeat a day.
    @Test(arguments: ["America/New_York", "Europe/Paris", "America/Santiago", "Asia/Beirut", "Asia/Tokyo", "Australia/Lord_Howe"])
    func clockChangesKeepDaysInStep(zone: String) throws {
        let calendar = StudyCalendar(timeZone: TimeZone(identifier: zone)!)
        let first = calendar.day(of: Date(timeIntervalSince1970: 1_798_000_000))
        for day in first..<(first + 800) {
            let noon = calendar.date(of: day)
            #expect(calendar.day(of: noon) == day)
            #expect(calendar.day(of: noon + 11 * 3600) == day)
        }
    }
}
