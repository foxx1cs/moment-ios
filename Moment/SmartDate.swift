import Foundation

/// A suggestion stays editable. Ambiguous or impossible dates never silently change the draft.
struct SmartDate: Equatable {
    let title: String
    let date: Date

    private static let months = [
        ["января", "январь", "january", "jan"], ["февраля", "февраль", "february", "feb"],
        ["марта", "март", "march", "mar"], ["апреля", "апрель", "april", "apr"],
        ["мая", "май", "may"], ["июня", "июнь", "june", "jun"],
        ["июля", "июль", "july", "jul"], ["августа", "август", "august", "aug"],
        ["сентября", "сентябрь", "september", "sept", "sep"], ["октября", "октябрь", "october", "oct"],
        ["ноября", "ноябрь", "november", "nov"], ["декабря", "декабрь", "december", "dec"]
    ]

    private static let patterns: [NSRegularExpression] = {
        let names = months.flatMap { $0 }.joined(separator: "|")
        let time = #"(?:\s+(?:(?:в|at)\s+)?(\d{1,2})(?::(\d{2})(?::(\d{2}))?)?\s*(am|pm)?)?"#
        let year = #"(?:,?\s+(\d{4})(?:\s*г\.?)?)?"#
        let patterns = [
            #"(?:через|in)\s+(\d{1,6})\s*(секунд[уы]?|seconds?|secs?|минут[уы]?|minutes?|mins?|час(?:а|ов)?|hours?|hrs?|день|дня|дней|days?)"#,
            #"(сегодня|завтра|послезавтра|вчера|today|tomorrow|yesterday)"# + time,
            #"(\d{1,2})\s+("# + names + ")" + year + time,
            "(" + names + #")\s+(\d{1,2})(?:st|nd|rd|th)?"# + year + time,
            #"(\d{1,2})\.(\d{1,2})(?:\.(\d{4}))?"# + time,
            #"(\d{4})-(\d{2})-(\d{2})"# + time
        ]
        return patterns.map { try! NSRegularExpression(pattern: #"(?:^|\s)(?:(?:on|на)\s+)?"# + $0 + #"\s*$"#,
                                                      options: .caseInsensitive) }
    }()

    static func parse(_ input: String, now: Date = .now, calendar: Calendar = .current,
                      past: Bool = false) -> SmartDate? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines) as NSString
        let full = NSRange(location: 0, length: text.length)
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = calendar.timeZone
        for (index, pattern) in patterns.enumerated() {
            guard let match = pattern.firstMatch(in: text as String, range: full) else { continue }
            let title = text.substring(to: match.range.location)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",—")))
            guard !title.isEmpty else { return nil }
            func field(_ i: Int) -> String {
                let r = match.range(at: i)
                return r.location == NSNotFound ? "" : text.substring(with: r).lowercased()
            }

            if index == 0 {
                guard let count = Int(field(1)), count > 0 else { return nil }
                let unit: Calendar.Component
                switch field(2).first {
                case "с", "s": unit = .second
                case "м", "m": unit = .minute
                case "ч", "h": unit = .hour
                default: unit = .day
                }
                let rounded = Date(timeIntervalSinceReferenceDate: floor(now.timeIntervalSinceReferenceDate))
                guard let date = civil.date(byAdding: unit, value: count, to: rounded) else { return nil }
                return SmartDate(title: title, date: date)
            }

            let clock = index == 1 ? 2 : 4
            var hour = Int(field(clock)) ?? 0
            let minute = Int(field(clock + 1)) ?? 0
            let second = Int(field(clock + 2)) ?? 0
            let suffix = field(clock + 3)
            if !suffix.isEmpty {
                guard (1...12).contains(hour) else { return nil }
                hour = hour % 12 + (suffix == "pm" ? 12 : 0)
            }
            guard hour < 24, minute < 60, second < 60 else { return nil }

            var day: Int?
            var month: Int?
            var year: Int?
            switch index {
            case 1:
                let offsets = ["сегодня": 0, "today": 0, "завтра": 1, "tomorrow": 1,
                               "послезавтра": 2, "вчера": -1, "yesterday": -1]
                guard let offset = offsets[field(1)], let date = civil.date(byAdding: .day, value: offset, to: now)
                else { return nil }
                let parts = civil.dateComponents([.year, .month, .day], from: date)
                (year, month, day) = (parts.year, parts.month, parts.day)
            case 2, 3:
                day = Int(field(index == 2 ? 1 : 2))
                let name = field(index == 2 ? 2 : 1)
                month = months.firstIndex { $0.contains(name) }.map { $0 + 1 }
                year = Int(field(3))
            case 4:
                (day, month, year) = (Int(field(1)), Int(field(2)), Int(field(3)))
            default:
                (year, month, day) = (Int(field(1)), Int(field(2)), Int(field(3)))
            }
            guard let day, let month, (1...31).contains(day), (1...12).contains(month) else { return nil }
            let baseYear = year ?? civil.component(.year, from: now)
            // Walk across leap years, including the exception at a century boundary.
            for step in 0...(year == nil ? 8 : 0) {
                let candidate = baseYear + (past ? -step : step)
                let parts = DateComponents(year: candidate, month: month, day: day, hour: hour,
                                           minute: minute, second: second)
                guard candidate > 0, let date = civil.date(from: parts),
                      civil.date(date, matchesComponents: parts) else {
                    if year == nil && day == 29 && month == 2 { continue }
                    return nil
                }
                if year != nil || (past ? date <= now : date > now) {
                    return SmartDate(title: title, date: date)
                }
            }
            return nil
        }
        return nil
    }
}
