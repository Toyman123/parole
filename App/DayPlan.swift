import Foundation

/// Reads what someone types about their day: "finish essay by 5, gym at 6 and class 2-3:30".
enum DayReader {
    private static let clock = #"(?:(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)?|(noon|midnight))"#
    private static let lead = #"(?:\b(?:is\s+|it'?s\s+)?(due\s+at|due\s+by|due|by|before|at|from|around|@)\s*)"#

    private static func groups(_ pattern: String, _ s: String) -> [String?]? {
        guard let r = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } }
    }

    /// Splits one message into separate things to do.
    static func split(_ s: String) -> [String] {
        let verbs = "i|have|need|gotta|then|also|go|finish|do|call|text|email|study|work|clean|write|read|get|pick|buy|make|pay|submit|send|practice|gym|class|dinner|lunch|laundry|dishes|groceries"
        let t = s.replacingOccurrences(of: #"\s+(?:and\s+)?then\s+|\s*;\s*"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+and\s+(?=(?:"# + verbs + #")\b)"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        return t.split { $0 == "," || $0.isNewline }.map(String.init)
    }

    /// Finds a time and takes it out of the title. Without am or pm it picks the next one that comes.
    static func todo(_ s: String, now: Date, calendar: Calendar = .current) -> Todo {
        guard let (m, rest) = TaskSize.said(s) else { return timed(s, now: now, calendar: calendar) }
        var t = timed(rest, now: now, calendar: calendar); t.minutes = m; t.sizeSaid = true; return t
    }
    private static func timed(_ s: String, now: Date, calendar: Calendar) -> Todo {
        var t = Todo(title: s)
        // Another day's deadline doesn't press today.
        if groups(#"\b(tomorrow|tmrw|next week|(?:on |by |due )(?:mon|tues|wednes|thurs|fri|satur|sun)(?:day)?)\b"#, s) != nil { return t }
        let range = #"\s*(?:-|–|to|til|till|until)\s*"# + clock
        let g: [String?], start: Date?
        if let m = groups(lead + "?" + #"\b"# + clock + range + #"\b"#, s), let a = when(m[2], m[3], m[4] ?? m[8], m[5], now.addingTimeInterval(-3 * 3600), calendar) ?? when(m[2], m[3], m[4], m[5], now, calendar) {
            // A range such as "class 2-3:30" is something happening, not a deadline.
            guard m[1] != nil || m[4] != nil || m[8] != nil || m[3] != nil || m[7] != nil || groups(#"\b(class|work|shift|meeting|practice|lecture|gym|lab)\b"#, s) != nil else { return t }
            t.at = a; t.until = when(m[6], m[7], m[8], m[9], a, calendar); t.isEvent = true
            t.title = tidy(s, removing: m[0]!); return t
        } else if let m = groups(lead + clock + #"\b(?!\s*(?:pages?|problems?|questions?|things?|people|%))"#, s) { g = m; start = when(m[2], m[3], m[4], m[5], now, calendar) }
        else if let m = groups(#"()\b(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)()"#, s) { g = m; start = when(m[2], m[3], m[4], nil, now, calendar) }
        else if let m = groups(#"()()()()\b(noon|midnight)\b"#, s) { g = m; start = when(nil, nil, nil, m[5], now, calendar) }
        else { return t }
        guard let start else { return t }
        let w = (g[1] ?? "").lowercased()
        t.at = start; t.isEvent = !(w.hasPrefix("due") || w == "by" || w == "before")
        t.title = tidy(s, removing: g[0]!)
        return t
    }
    private static func tidy(_ s: String, removing: String) -> String {
        let r = s.replacingOccurrences(of: removing, with: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+(is|it's|its|today|tonight)?\s*$"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        return r.isEmpty ? s : r
    }
    private static func when(_ h: String?, _ m: String?, _ half: String?, _ word: String?, _ now: Date, _ cal: Calendar) -> Date? {
        var hours: [Int], sure = true
        if let word { hours = [word.lowercased() == "noon" ? 12 : 0] }
        else {
            guard let h = h.flatMap(Int.init), h < 24 else { return nil }
            if let half { guard (1...12).contains(h) else { return nil }; hours = [h % 12 + (half.lowercased().hasPrefix("p") ? 12 : 0)] }
            else if h == 0 || h > 12 { hours = [h] } else { hours = [h % 12, h % 12 + 12]; sure = false }
        }
        let min = m.flatMap(Int.init) ?? 0; guard min < 60 else { return nil }
        // The day runs from 4 a.m. to 4 a.m., so "midnight" is tonight.
        let dayStart = cal.startOfDay(for: now.addingTimeInterval(-Double(Day.startHour) * 3600))
        let options = hours.flatMap { h -> [Date] in
            guard let base = cal.date(byAdding: .day, value: h < Day.startHour ? 1 : 0, to: dayStart), let d = cal.date(bySettingHour: h, minute: min, second: 0, of: base) else { return [] }
            return [d]
        }.sorted()
        return options.first { $0 > now } ?? (sure ? options.first : nil)
    }

    /// "for 20 minutes", "half an hour". Time already spent ("studied for 3 hours") doesn't count.
    static func minutesAsked(_ s: String) -> Int? {
        if groups(#"\b(worked|studied|been|spent|after|did|finished|ago)\b"#, s) != nil { return nil }
        if groups(#"\bhalf an? hour\b"#, s) != nil { return 30 }
        if groups(#"\b(an|one|1) (hour|hr)\b"#, s) != nil { return 60 }
        if let g = groups(#"\b(\d{1,3})\s*-?\s*(m|min|mins|minutes?|hours?|hrs?)\b"#, s), let n = Int(g[1]!), n > 0 { return g[2]!.lowercased().hasPrefix("h") ? n * 60 : n }
        let words = ["one": 1, "two": 2, "five": 5, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30]
        if let g = groups(#"\b(one|two|five|ten|fifteen|twenty|thirty) (min|mins|minutes?)\b"#, s) { return words[g[1]!.lowercased()] }
        return nil
    }
    static func spell(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .spellOut; f.locale = Locale(identifier: "en_US")
        return f.string(from: n as NSNumber) ?? "\(n)"
    }
    static func clockText(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = Calendar.current.component(.minute, from: d) == 0 ? "h a" : "h:mm a"; return f.string(from: d)
    }
}

extension Todo {
    /// "by 5 PM" or "6 PM", shown beside the task.
    var clock: String? { at.map { (isEvent == true ? "" : "by ") + DayReader.clockText($0) } }
    func isOn(_ now: Date) -> Bool { guard !done, isEvent == true, let at else { return false }; return at <= now && now < (until ?? at.addingTimeInterval(3600)) }
    func isLate(_ now: Date) -> Bool { guard !done, isEvent != true, let at else { return false }; return at <= now }
}

/// Weighs an answer against the whole day. Every judge's answer goes through this, so even an AI can't
/// hand out a break right before a deadline or let an app run into the next thing.
struct DaySense {
    let p: Plea
    static let longest = 30, usual = 15, plenty = 60

    var onNow: Todo? { p.left.first { $0.isOn(p.time) } }
    var late: Todo? { p.left.first { $0.isLate(p.time) } }
    /// The next thing with a time on it.
    var coming: Todo? { p.left.filter { ($0.at ?? .distantPast) > p.time }.min { $0.at! < $1.at! } }
    var minutesToNext: Int? { coming?.at.map { Int($0.timeIntervalSince(p.time) / 60) } }
    /// What to point him at: running now, late, soonest, then the list in order.
    var next: Todo? { onNow ?? late ?? coming ?? p.left.first(where: \.isStale) ?? RuleJudge().match(p.avoids, in: p.tasks).map { p.tasks[$0] } ?? p.left.first }
    /// The task this is for, if the reason names one. Its own deadline shouldn't count against it.
    private var helping: Todo? { RuleJudge().match(p.message, in: p.tasks).map { p.tasks[$0] } }
    private func presses(_ t: Todo) -> Bool { t.isEvent == true || t.id != helping?.id }
    var earned: Bool { p.doneCount > p.breaksTaken }

    /// Why a break can't happen right now, if it can't.
    var noBreak: String? {
        if let t = onNow { return "\(quoted(t.title)) is right now. Go." }
        if let t = late { return "\(quoted(t.title)) was due at \(DayReader.clockText(t.at!)). That first." }
        if let t = coming, let m = minutesToNext, m <= 60 { return "\(quoted(t.title)) is \(t.isEvent == true ? "in" : "due in") \(m < 2 ? "a minute" : "\(m) minutes"). Not now." }
        if let t = p.left.first(where: \.isStale) { return "\(quoted(t.title)) has been on here \(DayReader.spell((t.daysCarried ?? 0) + 1)) days. That first." }
        if !earned { return "Finish one thing, then ask me again." }
        return load == .swamped ? "\(pile) Knock out another first." : nil
    }
    static func hours(_ m: Int) -> String { let h = max(1, Int((Double(m) / 60).rounded())); return "about \(h == 1 ? "an hour" : "\(DayReader.spell(h)) hours")" }
    enum Load { case light, busy, swamped }
    /// Minutes of work left, by size and not by count.
    var workLeft: Int { p.left.reduce(0) { $0 + $1.size } }
    /// Minutes until 11 p.m.
    var dayLeft: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: p.time), h = c.hour ?? 0
        return h < Day.startHour ? 0 : max(0, 23 * 60 - h * 60 - (c.minute ?? 0))
    }
    /// A deadline that needs most of the time still left before it.
    var crunch: Todo? { p.left.first { t in t.isEvent != true && presses(t) && t.at.map { $0 > p.time && Double(t.size) > 0.6 * $0.timeIntervalSince(p.time) / 60 } == true } }
    /// How full the day is: the size of what's left against the time left to do it.
    var load: Load {
        if late.map(presses) == true || crunch != nil { return .swamped }
        let share = Double(workLeft) / Double(max(1, dayLeft))
        return workLeft > 330 || share > 0.9 && workLeft > 0 ? .swamped : workLeft >= 200 || share > 0.6 ? .busy : .light
    }
    var dayRunningOut: Bool { workLeft > dayLeft }
    /// The most time he'd give for this. His call, whatever they ask for.
    func cap(isBreak: Bool) -> Int {
        let work = helping != nil
        var c = switch load { case .light: work ? 30 : 15; case .busy: work ? 15 : 10; case .swamped: work ? 10 : 5 }
        if isBreak { c = min(c, minutesToNext.map { $0 <= 180 } == true ? 5 : 10) }
        if DayReader.minutesAsked(p.message) == nil { c = min(c, Self.usual) }
        if onNow != nil || late.map(presses) == true || p.usedMinutes >= Self.plenty { c = min(c, 5) }
        if let t = coming, let m = minutesToNext, presses(t) { c = min(c, t.isEvent == true ? max(3, m - 5) : m <= 60 ? 10 : c) }
        return max(1, c)
    }
    /// What makes today too full, in his words.
    private var pile: String {
        if let t = late, presses(t) { return "\(quoted(t.title)) is late." }
        if let t = crunch { return "\(quoted(t.title)) is due at \(DayReader.clockText(t.at!)) and takes a while." }
        if dayRunningOut { return "It’s \(DayReader.clockText(p.time)) and there’s \(Self.hours(workLeft)) of work left." }
        if let big = p.left.max(by: { $0.size < $1.size }), big.size * 2 > workLeft, p.left.count > 1 || big.size >= 200 { return "\(quoted(big.title)) is a big one." }
        return "You’ve got \(Self.hours(workLeft)) of work left."
    }
    /// Said when the app is out, if the day is why the time is short.
    func note(minutes: Int) -> String? {
        let asked = DayReader.minutesAsked(p.message) ?? 0
        if let t = onNow { return "\(quoted(t.title)) is on right now." }
        if let t = late, presses(t) { return "\(quoted(t.title)) is late." }
        if let t = coming, let m = minutesToNext, m <= 60, presses(t) { return "\(quoted(t.title)) is \(t.isEvent == true ? "at" : "due at") \(DayReader.clockText(t.at!))." }
        if p.usedMinutes >= Self.plenty { return "You’ve had \(p.usedMinutes) already today." }
        return asked > minutes ? "\(asked) was too many." : nil
    }
    func weigh(_ v: Verdict) -> Verdict {
        var v = v
        guard v.decision == .open else { return v }
        if v.isBreak, let no = noBreak { return Verdict(decision: .refuse, line: no, finished: v.finished, removed: v.removed, added: v.added) }
        let most = cap(isBreak: v.isBreak)
        if let want = DayReader.minutesAsked(p.message) {
            // Swamped and asking for a lot: that's a no, with what he'd accept instead.
            if want > most, load == .swamped {
                return Verdict(decision: .refuse, line: "\(want) minutes? \(pile) No. \(DayReader.spell(most).capitalized), if you’re quick.", reason: v.reason, finished: v.finished, removed: v.removed, added: v.added, offer: most)
            }
            v.minutes = want
        }
        v.minutes = min(most, max(1, v.minutes == 0 ? 10 : v.minutes))
        return v
    }
}
