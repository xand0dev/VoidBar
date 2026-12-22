import Foundation

/// The New Year look: when it is on, and what the clock says around midnight.
///
/// Everything here is a plain function of a date, so the few minutes that
/// matter once a year can be tested on any day.
enum Season {
    /// The current time, or the moment a capture asks for.
    static func now(_ date: Date = Date()) -> Date {
        #if DEBUG
        date.addingTimeInterval(captureOffset)
        #else
        date
        #endif
    }

    #if DEBUG
    /// VOIDBAR_CAPTURE_DATE=2026-12-31T23:59:50 moves a capture's clock there.
    /// Ignored outside a capture.
    private static let captureOffset: TimeInterval = {
        let env = ProcessInfo.processInfo.environment
        guard env["VOIDBAR_CAPTURE_DIR"]?.isEmpty == false, let text = env["VOIDBAR_CAPTURE_DATE"] else { return 0 }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return parser.date(from: text)?.timeIntervalSinceNow ?? 0
    }()
    #endif

    /// Years are counted in the Gregorian calendar whatever the Mac is set to:
    /// the midnight of 31 December is the one this is about.
    static func calendar(_ zone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    /// 15 December to 14 January, both days included.
    static func isOn(_ date: Date, calendar: Calendar = Season.calendar()) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        return (month == 12 && day >= 15) || (month == 1 && day <= 14)
    }

    enum Clock: Equatable {
        case time
        /// The last hour of the year: seconds left until midnight.
        case countdown(seconds: Int, year: Int)
        /// The first five minutes of the new one.
        case arrived(year: Int)
    }

    static func clock(_ date: Date, calendar: Calendar = Season.calendar()) -> Clock {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let hour = parts.hour, let minute = parts.minute, let second = parts.second else { return .time }
        if month == 12, day == 31, hour == 23 {
            return .countdown(seconds: 3600 - minute * 60 - second, year: year + 1)
        }
        if month == 1, day == 1, hour == 0, minute < 5 { return .arrived(year: year) }
        return .time
    }

    /// The year to come and the whole days left until it, while December
    /// lasts. Nil in the last day, when the clock itself takes over.
    static func daysLeft(_ date: Date, calendar: Calendar = Season.calendar()) -> (days: Int, year: Int)? {
        let year = calendar.component(.year, from: date)
        guard isOn(date, calendar: calendar), calendar.component(.month, from: date) == 12,
              let next = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)),
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: next).day,
              days > 1 else { return nil }
        return (days, year + 1)
    }
}
