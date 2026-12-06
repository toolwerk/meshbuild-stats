import Foundation

public enum Format {
    /// `0:32`, `7:48`, `1:02:03`.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// Zeitspanne in Worten: `4 s`, `3 Min.`, `2 Std.`, `3 Tagen`.
    public static func span(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        switch s {
        case ..<60: return "\(s) s"
        case ..<3600: return "\(s / 60) Min."
        case ..<86_400: return "\(s / 3600) Std."
        default:
            let days = s / 86_400
            return days == 1 ? "1 Tag" : "\(days) Tagen"
        }
    }

    /// `vor 4 s`, `vor 3 Min.`; unter 2 s `gerade eben`.
    public static func ago(_ date: Date, now: Date) -> String {
        let s = now.timeIntervalSince(date)
        if s < 2 { return "gerade eben" }
        let text = span(s)
        return "vor " + (text == "1 Tag" ? "1 Tag" : text)
    }

    /// Minuten für Kacheln: `38 Min.`, `2,5 Std.`.
    public static func minutes(_ seconds: TimeInterval) -> String {
        let m = seconds / 60
        if m < 120 { return "\(Int(m.rounded())) Min." }
        return "\(decimal(m / 60, digits: 1)) Std."
    }

    public static func decimal(_ value: Double, digits: Int = 1) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded())) %"
    }

    /// `14:05` heute, sonst `Do 14:05`.
    public static func clock(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = calendar.isDate(date, inSameDayAs: now) ? "HH:mm" : "EE HH:mm"
        return f.string(from: date).replacingOccurrences(of: ".", with: "")
    }

    public static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "dd.MM.yyyy"
        return f.string(from: date)
    }

    public static func weekday(_ date: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "EE"
        return f.string(from: date).replacingOccurrences(of: ".", with: "")
    }
}
