import Foundation

enum DateParsing {
    static let displayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "MM-dd"
        return f
    }()

    static let timestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let inputFormatters: [DateFormatter] = {
        let patterns = [
            "yyyy-MM-dd",
            "yyyy/MM/dd",
            "yyyy.MM.dd",
            "yyyy-M-d",
            "yyyy/M/d",
            "yyyy.M.d",
            "yyyy年M月d日",
            "yyyyMMdd",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd'T'HH:mm:ss"
        ]
        return patterns.map { pattern in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.calendar = Calendar(identifier: .gregorian)
            f.timeZone = .current
            f.dateFormat = pattern
            return f
        }
    }()

    static func formatDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return displayFormatter.string(from: date)
    }

    static func formatShortDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return shortDateFormatter.string(from: date)
    }

    static func formatTimestamp(_ date: Date?) -> String {
        guard let date else { return "尚未刷新" }
        return timestampFormatter.string(from: date)
    }

    static func formatTimestampWithWeekday(_ date: Date?, calendar: Calendar = .current) -> String {
        guard let date else { return "尚未刷新" }
        let weekdayNames = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let wd = calendar.component(.weekday, from: date)
        let wdStr = (wd >= 1 && wd <= 7) ? weekdayNames[wd] : ""
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.calendar = Calendar(identifier: .gregorian)
        df.timeZone = .current
        df.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter()
        tf.locale = Locale(identifier: "zh_CN")
        tf.calendar = Calendar(identifier: .gregorian)
        tf.timeZone = .current
        tf.dateFormat = "HH:mm"
        return "\(df.string(from: date))（\(wdStr)）\(tf.string(from: date))"
    }

    /// Parses common date strings and Excel 1900 serial numbers into local start-of-day Dates.
    static func parse(_ raw: String?, calendar: Calendar = .current) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let serial = Double(trimmed), serial >= 25569, serial <= 73050 {
            return dateFromExcelSerial(serial, calendar: calendar)
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: trimmed) {
            return calendar.startOfDay(for: d)
        }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) {
            return calendar.startOfDay(for: d)
        }

        for formatter in inputFormatters {
            if let parsed = formatter.date(from: trimmed) {
                return calendar.startOfDay(for: parsed)
            }
        }
        return nil
    }

    static func parseTimestamp(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: trimmed) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }
        for formatter in inputFormatters {
            if let d = formatter.date(from: trimmed) { return d }
        }
        return nil
    }

    /// Excel 1900 date system: day 1 = 1900-01-01, Lotus 1-2-3 leap-year offset => day 0 = 1899-12-30.
    static func dateFromExcelSerial(_ serial: Double, calendar: Calendar = .current) -> Date? {
        var comps = DateComponents()
        comps.year = 1899
        comps.month = 12
        comps.day = 30
        guard let epoch = calendar.date(from: comps) else { return nil }
        let wholeDays = Int(floor(serial))
        return calendar.date(byAdding: .day, value: wholeDays, to: epoch).map { calendar.startOfDay(for: $0) }
    }

    /// Extracts week label and optional anchor date from a GDV filename, e.g. "Apple_Reseller_Q4W4_20261130.xlsx".
    static func extractWeekInfo(fromFileName fileName: String, calendar: Calendar = .current) -> (label: String, anchorDate: Date?) {
        let base = (fileName as NSString).deletingPathExtension
        var parts: [String] = []
        var anchorDate: Date?

        // Match QxWy (e.g. Q4W4) or Wxx
        if let qRange = base.range(of: #"Q[1-4]W\d{1,2}"#, options: [.regularExpression, .caseInsensitive]) {
            parts.append(String(base[qRange]).uppercased())
        } else if let wRange = base.range(of: #"(?:^|[_\-\s])W\d{1,2}(?:$|[_\-\s])"#, options: [.regularExpression, .caseInsensitive]) {
            let cleaned = String(base[wRange]).trimmingCharacters(in: CharacterSet(charactersIn: "_- "))
            parts.append(cleaned.uppercased())
        }

        // Match YYYYMMDD or YYYY-MM-DD
        if let dRange = base.range(of: #"20\d{2}[-_.]?\d{2}[-_.]?\d{2}"#, options: .regularExpression) {
            let token = String(base[dRange])
            let digits = token.filter(\.isNumber)
            if digits.count == 8 {
                parts.append(digits)
                anchorDate = parse(digits, calendar: calendar)
            }
        }

        if parts.isEmpty {
            return (base, nil)
        }
        return (parts.joined(separator: "_"), anchorDate)
    }

    /// Computes Monday..Thursday cutoff (and Sunday) of the business week containing `date`.
    /// Stage 3 & 4 rule: GDV compares ONLY the GDV file's own week (Monday through Thursday cutoff).
    struct GDVWeekWindow: Equatable, Sendable {
        let monday: Date
        let thursday: Date
        let sunday: Date
        let label: String          // e.g. "2026-11-23 ~ 11-26（截至周四）"
        let shortLabel: String     // e.g. "2026-W48（11-23~11-26）"

        func containsForGDVCutoff(_ date: Date, calendar: Calendar = .current) -> Bool {
            let d = calendar.startOfDay(for: date)
            return d >= monday && d <= thursday
        }

        func isSameWeek(as other: GDVWeekWindow, calendar: Calendar = .current) -> Bool {
            calendar.isDate(monday, inSameDayAs: other.monday)
        }
    }

    static func gdvWeekWindow(containing date: Date, calendar: Calendar = .current) -> GDVWeekWindow {
        var cal = calendar
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4 // ISO-8601 week numbering
        let start = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: start) // Sun=1, Mon=2..Sat=7
        let offsetFromMonday = (weekday == 1) ? 6 : (weekday - 2)
        let monday = cal.date(byAdding: .day, value: -offsetFromMonday, to: start) ?? start
        let thursday = cal.date(byAdding: .day, value: 3, to: monday) ?? start
        let sunday = cal.date(byAdding: .day, value: 6, to: monday) ?? start
        let year = cal.component(.yearForWeekOfYear, from: monday)
        let weekOfYear = cal.component(.weekOfYear, from: monday)
        let label = "\(formatDate(monday)) ~ \(formatShortDate(thursday))（截至周四）"
        let shortLabel = String(format: "%04d-W%02d（%@~%@）", year, weekOfYear, formatShortDate(monday), formatShortDate(thursday))
        return GDVWeekWindow(monday: monday, thursday: thursday, sunday: sunday, label: label, shortLabel: shortLabel)
    }

    /// Returns Monday of the previous completed GDV reporting week before `referenceDate`
    /// (since GDV is submitted on Monday for the preceding Mon..Thu week, e.g. on 2026-12-03 -> 2026-11-23).
    static func previousGDVWeekMonday(before referenceDate: Date, calendar: Calendar = .current) -> Date {
        let current = gdvWeekWindow(containing: referenceDate, calendar: calendar)
        return calendar.date(byAdding: .day, value: -7, to: current.monday) ?? current.monday
    }

    /// Computes Thursday of the ISO/Monday-starting week containing `date`.
    /// Business rule: ERP出库当周就要报GDV，截止到周四，周一校验；不再N+1.
    static func thursdayOfSameWeek(as date: Date, calendar: Calendar = .current) -> Date {
        gdvWeekWindow(containing: date, calendar: calendar).thursday
    }
}
