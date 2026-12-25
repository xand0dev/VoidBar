import Foundation

/// Reads the tasks out of an iCalendar feed (RFC 5545): the part TickTick's
/// subscription uses, without expanding repeating rules.
enum ICalTasks {
    static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> [TickTickTask] {
        var tasks: [TickTickTask] = []
        var task: Draft?
        /// Alarms sit inside an event and carry a SUMMARY of their own.
        var nested = 0

        for line in unfolded(text) {
            guard let property = Property(line) else { continue }
            let kind = property.value.uppercased()
            switch property.name {
            case "BEGIN" where kind == "VTODO" || kind == "VEVENT":
                task = Draft()
                nested = 0
            case "BEGIN" where task != nil:
                nested += 1
            case "END" where kind == "VTODO" || kind == "VEVENT":
                if let task { tasks.append(task.finished(index: tasks.count, now: now)) }
                task = nil
            case "END" where task != nil:
                nested = max(0, nested - 1)
            default:
                if nested == 0 { task?.read(property, calendar: calendar) }
            }
        }

        // What is left to do first, soonest on top, undated last.
        return tasks.enumerated().sorted { a, b in
            if a.element.isCompleted != b.element.isCompleted { return !a.element.isCompleted }
            let left = a.element.dueDate ?? .distantFuture, right = b.element.dueDate ?? .distantFuture
            return left == right ? a.offset < b.offset : left < right
        }.map(\.element)
    }

    /// Long lines are cut with a line break and one space or tab.
    static func unfolded(_ text: String) -> [String] {
        var lines: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if let first = raw.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else {
                lines.append(raw)
            }
        }
        return lines
    }

    /// `NAME;PARAM=value:the value`.
    struct Property {
        let name: String
        let parameters: [String: String]
        let value: String

        init?(_ line: String) {
            // A quoted parameter may hold a colon of its own.
            var quoted = false
            guard let colon = line.firstIndex(where: { character in
                if character == "\"" { quoted.toggle() }
                return character == ":" && !quoted
            }) else { return nil }
            let head = line[..<colon].components(separatedBy: ";")
            name = head[0].trimmingCharacters(in: .whitespaces).uppercased()
            guard !name.isEmpty else { return nil }
            var parameters: [String: String] = [:]
            for part in head.dropFirst() {
                let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
                if pair.count == 2 { parameters[pair[0].uppercased()] = pair[1].trimmingCharacters(in: ["\""]) }
            }
            self.parameters = parameters
            value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    static func unescaped(_ value: String) -> String {
        var result = ""
        var escaping = false
        for character in value {
            if escaping {
                result.append(character == "n" || character == "N" ? " " : character)
                escaping = false
            } else if character == "\\" {
                escaping = true
            } else {
                result.append(character)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `20261225`, `20261225T090000`, `20261225T090000Z`, or with a `TZID`.
    static func date(_ property: Property, calendar: Calendar) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = property.parameters["TZID"].flatMap(TimeZone.init(identifier:)) ?? calendar.timeZone
        if property.value.count == 8 {
            // A whole day is the same day everywhere.
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "yyyyMMdd"
        } else if property.value.hasSuffix("Z") {
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        } else {
            formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        }
        return formatter.date(from: property.value)
    }

    private struct Draft {
        var uid = ""
        var title = ""
        var isCompleted = false
        var priority = 0
        var due: Date?
        var start: Date?
        var repeats = false

        mutating func read(_ property: Property, calendar: Calendar) {
            switch property.name {
            case "UID": uid = property.value
            case "SUMMARY": title = ICalTasks.unescaped(property.value)
            case "STATUS": isCompleted = property.value.uppercased() == "COMPLETED"
            case "COMPLETED": isCompleted = true
            case "PRIORITY": priority = Self.level(Int(property.value) ?? 0)
            case "DUE": due = ICalTasks.date(property, calendar: calendar)
            case "DTSTART": start = ICalTasks.date(property, calendar: calendar)
            case "RRULE": repeats = true
            default: break
            }
        }

        /// iCalendar counts 1 (highest) to 9; TickTick shows high, medium, low
        /// as 5, 3, 1.
        static func level(_ priority: Int) -> Int {
            switch priority {
            case 1...4: return 5
            case 5: return 3
            case 6...9: return 1
            default: return 0
            }
        }

        func finished(index: Int, now: Date) -> TickTickTask {
            var date = due ?? start
            // The date of a repeating task is its first time. In the past it
            // says nothing about the next one, and "overdue" would be a lie.
            if repeats, let first = date, first < now { date = nil }
            return TickTickTask(
                // Repeats of one task share a UID.
                id: "\(uid)#\(index)",
                title: title.isEmpty ? localized("Untitled") : title,
                isCompleted: isCompleted,
                dueDate: date,
                priority: priority
            )
        }
    }
}
