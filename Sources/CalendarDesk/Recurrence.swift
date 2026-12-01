import Foundation

// MARK: - Recurrence (RRULE)

struct RRule {
    var freq = "DAILY"
    var interval = 1
    var count: Int?
    var until: Date?
    var byday: [(ord: Int?, wd: Int)] = []   // wd: Calendar weekday, Sunday = 1
    var bymonthday: [Int] = []
}

let weekdayMap = ["SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7]

func parseRRule(_ value: String, dtstartParams: [String: String]) -> RRule {
    var r = RRule()
    for part in value.split(separator: ";") {
        let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
        guard kv.count == 2 else { continue }
        switch kv[0].uppercased() {
        case "FREQ": r.freq = kv[1].uppercased()
        case "INTERVAL": r.interval = max(1, Int(kv[1]) ?? 1)
        case "COUNT": r.count = Int(kv[1])
        case "UNTIL": r.until = parseDate(Prop(name: "UNTIL", params: dtstartParams.filter { $0.key == "TZID" }, value: kv[1]))?.date
        case "BYDAY":
            for d in kv[1].split(separator: ",") {
                let s = String(d)
                guard s.count >= 2, let wd = weekdayMap[String(s.suffix(2)).uppercased()] else { continue }
                let ordStr = String(s.dropLast(2))
                r.byday.append((ord: ordStr.isEmpty ? nil : Int(ordStr), wd: wd))
            }
        case "BYMONTHDAY": r.bymonthday = kv[1].split(separator: ",").compactMap { Int($0) }
        default: break
        }
    }
    return r
}

func expand(start: Date, tz: TimeZone, rule: RRule, until windowEnd: Date) -> [Date] {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz; cal.firstWeekday = 2
    let tod = cal.dateComponents([.hour, .minute, .second], from: start)
    let startDay = cal.startOfDay(for: start)
    var out: [Date] = []
    var n = 0

    // returns false when generation must stop
    func emit(_ day: Date) -> Bool {
        guard let d = cal.date(bySettingHour: tod.hour ?? 0, minute: tod.minute ?? 0, second: tod.second ?? 0, of: day) else { return true }
        if d < start { return true }
        if let u = rule.until, d > u { return false }
        if let c = rule.count, n >= c { return false }
        n += 1
        if d > windowEnd { return false }
        out.append(d)
        return true
    }
    func addDays(_ d: Date, _ k: Int) -> Date { cal.date(byAdding: .day, value: k, to: d) ?? d }
    func monOffset(_ weekday: Int) -> Int { (weekday + 5) % 7 }   // Mon = 0 ... Sun = 6

    for k in 0..<10000 {
        let step = k * rule.interval
        switch rule.freq {
        case "DAILY":
            if !emit(addDays(startDay, step)) { return out }
        case "WEEKLY":
            let wdStart = cal.component(.weekday, from: startDay)
            let monday = addDays(startDay, -monOffset(wdStart))
            let periodMonday = addDays(monday, step * 7)
            let wds = (rule.byday.isEmpty ? [wdStart] : rule.byday.map { $0.wd }).sorted { monOffset($0) < monOffset($1) }
            for wd in wds { if !emit(addDays(periodMonday, monOffset(wd))) { return out } }
        case "MONTHLY":
            guard let anchor = cal.date(byAdding: .month, value: step, to: cal.date(from: cal.dateComponents([.year, .month], from: startDay))!) else { return out }
            if anchor > windowEnd { return out }
            let dayCount = cal.range(of: .day, in: .month, for: anchor)?.count ?? 30
            func day(_ dom: Int) -> Date? { (dom >= 1 && dom <= dayCount) ? addDays(anchor, dom - 1) : nil }
            var days: [Date] = []
            if !rule.byday.isEmpty {
                for (ord, wd) in rule.byday {
                    let matches = (1...dayCount).compactMap { day($0) }.filter { cal.component(.weekday, from: $0) == wd }
                    if let o = ord {
                        let idx = o > 0 ? o - 1 : matches.count + o
                        if idx >= 0 && idx < matches.count { days.append(matches[idx]) }
                    } else { days += matches }
                }
            } else if !rule.bymonthday.isEmpty {
                for m in rule.bymonthday { if let d = day(m > 0 ? m : dayCount + m + 1) { days.append(d) } }
            } else if let d = day(cal.component(.day, from: startDay)) { days.append(d) }
            for d in days.sorted() { if !emit(d) { return out } }
        case "YEARLY":
            guard let d = cal.date(byAdding: .year, value: step, to: startDay) else { return out }
            if cal.component(.day, from: d) != cal.component(.day, from: startDay) { continue }
            if !emit(d) { return out }
        default:
            return out
        }
    }
    return out
}

