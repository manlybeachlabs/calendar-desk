import Foundation

// MARK: - ICS parsing

struct Prop { var name: String; var params: [String: String]; var value: String }
typealias RawEvent = [String: [Prop]]

func unfold(_ text: String) -> [String] {
    var lines: [String] = []
    for raw in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
        if let f = raw.first, f == " " || f == "\t", !lines.isEmpty {
            lines[lines.count - 1] += raw.dropFirst()
        } else {
            lines.append(String(raw))
        }
    }
    return lines
}

func parseProp(_ line: String) -> Prop? {
    var inQuote = false
    var colon: String.Index?
    for i in line.indices {
        let c = line[i]
        if c == "\"" { inQuote.toggle() } else if c == ":" && !inQuote { colon = i; break }
    }
    guard let ci = colon else { return nil }
    let head = line[..<ci]
    let value = String(line[line.index(after: ci)...])
    let parts = head.split(separator: ";", omittingEmptySubsequences: false)
    guard let name = parts.first else { return nil }
    var params: [String: String] = [:]
    for p in parts.dropFirst() {
        let kv = p.split(separator: "=", maxSplits: 1)
        if kv.count == 2 { params[kv[0].uppercased()] = kv[1].replacingOccurrences(of: "\"", with: "") }
    }
    return Prop(name: name.uppercased(), params: params, value: value)
}

func unescape(_ s: String) -> String {
    s.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\N", with: "\n")
        .replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";")
        .replacingOccurrences(of: "\\\\", with: "\\")
}

func parseCalendar(_ text: String) -> [RawEvent] {
    var events: [RawEvent] = []
    var cur: RawEvent?
    var alarm = 0
    for line in unfold(text) {
        switch line {
        case "BEGIN:VEVENT": cur = [:]; alarm = 0
        case "END:VEVENT": if let c = cur { events.append(c) }; cur = nil
        case "BEGIN:VALARM": alarm += 1
        case "END:VALARM": alarm -= 1
        default:
            if cur != nil, alarm == 0, let p = parseProp(line) { cur![p.name, default: []].append(p) }
        }
    }
    return events
}

var fmtCache: [String: DateFormatter] = [:]
func parseFormatter(_ tz: TimeZone, _ fmt: String) -> DateFormatter {
    let key = tz.identifier + "|" + fmt
    if let f = fmtCache[key] { return f }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = tz; f.dateFormat = fmt
    fmtCache[key] = f
    return f
}

struct PDate { var date: Date; var allDay: Bool; var tz: TimeZone }

func parseDate(_ p: Prop) -> PDate? {
    let v = p.value.trimmingCharacters(in: .whitespaces)
    let isDate = p.params["VALUE"] == "DATE" || v.count == 8
    let utc = v.hasSuffix("Z")
    let tz: TimeZone
    if utc { tz = TimeZone(identifier: "UTC")! }
    else if let t = p.params["TZID"], let z = TimeZone(identifier: t) { tz = z }
    else { tz = .current }
    let s = utc ? String(v.dropLast()) : v
    guard let d = parseFormatter(tz, isDate ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss").date(from: s) else { return nil }
    return PDate(date: d, allDay: isDate, tz: tz)
}

