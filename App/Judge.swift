import Foundation

struct Todo: Codable, Equatable, Identifiable { var id = UUID(); var title: String; var done = false
    /// When it starts or is due, and when it ends, if they said.
    var at: Date?; var until: Date?; var isEvent: Bool?
    /// Minutes it takes, and whether they told us or it's a guess.
    var minutes: Int?; var sizeSaid: Bool?
    /// How many days it has been pushed back.
    var daysCarried: Int?
}
struct ChatLine: Codable, Equatable { enum Who: String, Codable { case me, him }; var who: Who; var text: String }

/// Everything the guard knows when he decides.
struct Plea: Equatable {
    var message: String
    var app: String?          // nil when iOS doesn't tell us the name
    var appChosen: Bool
    var appOut: Bool = false
    var tasks: [Todo]
    var goals: String = ""
    var avoids: String = ""      // what they say they always put off
    var history: [DayRecord] = []
    var chat: [ChatLine] = []
    var refusals = 0
    var vague = 0
    var breaksTaken = 0
    var usedMinutes = 0       // minutes already opened today
    var time = Date()

    var left: [Todo] { tasks.filter { !$0.done } }
    var doneCount: Int { tasks.count - left.count }
}

struct Verdict: Codable, Equatable {
    enum Decision: String, Codable, CaseIterable { case open, refuse, ask, chat }
    var decision: Decision
    var line: String
    var minutes: Int = 0
    var reason: String = ""
    /// Task numbers, counted from 1.
    var finished: [Int] = []
    var removed: [Int] = []
    var added: [String] = []
    var isBreak = false
    /// Minutes he'd accept instead, when the answer to their time was no.
    var offer: Int?

    static let maxTasks = 6
    /// The AI only suggests. This is where its answer is made safe.
    func checked(for p: Plea) -> Verdict {
        var v = self
        v.line = String(line.trimmingCharacters(in: .whitespacesAndNewlines).prefix(110))
        v.finished = Array(Set(finished.filter { p.tasks.indices.contains($0 - 1) && !p.tasks[$0 - 1].done })).sorted()
        v.removed = Array(Set(removed.filter { p.tasks.indices.contains($0 - 1) })).sorted()
        v.added = added.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.map { String($0.prefix(80)) }
        v.reason = String(reason.prefix(60))
        if v.decision == .open {
            if !p.appChosen || p.appOut || p.tasks.isEmpty { v.decision = .ask; v.minutes = 0; if !p.appChosen { v.line = "Which one? Tap a cell." } }
            else { v = DaySense(p: p).weigh(v) }
        } else { v.minutes = 0 }
        if v.line.isEmpty { v.line = v.decision == .open ? "Fair enough." : "Say that again?" }
        return v
    }
}

protocol Judge { func decide(_ p: Plea) async throws -> Verdict }

func short(_ s: String, _ n: Int = 24) -> String { s.count > n ? s.prefix(n - 1).trimmingCharacters(in: .whitespaces) + "…" : s }
func quoted(_ s: String) -> String { "“\(short(s))”" }

/// Tries the best judge first. The word rules always answer, so the guard never goes silent.
struct JudgePanel: Judge {
    var judges: [Judge]
    /// Who really made the last decision, so Settings never names an AI that isn't answering.
    static var lastUsed: String? {
        get { Shared.defaults.string(forKey: "lastJudge") }
        set { Shared.defaults.set(newValue, forKey: "lastJudge") }
    }
    func decide(_ p: Plea) async -> Verdict {
        if let v = Self.worried(p) { return v }
        for j in judges { if let v = try? await j.decide(p) { Self.lastUsed = String(describing: type(of: j)); return v.checked(for: p) } }
        Self.lastUsed = "RuleJudge"
        return CueJudge().verdict(p).checked(for: p)
    }
    /// If someone may be in danger, no AI and no bargaining. Always the same kind words.
    static func worried(_ p: Plea) -> Verdict? {
        let danger = #"\b(kill(ing)? my ?self|suicid\w*|end(ing)? my life|want to die|wanna die|hurt(ing)? my ?self|self.?harm\w*)\b"#
        guard p.message.replacingOccurrences(of: "’", with: "'").range(of: danger, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return Verdict(decision: .chat, line: "Forget the lock. Please call or text 988, or someone you trust. Right now.")
    }
    static func standard() -> JudgePanel {
        var j: [Judge] = []
        if let s = ClaudeJudge.configured() { j.append(s) }
        j.append(DeviceJudge())
        return JudgePanel(judges: j)
    }
}

/// Simple word rules. The backup for when no AI can be reached.
struct RuleJudge: Judge {
    func decide(_ p: Plea) async throws -> Verdict { verdict(p) }

    private func has(_ s: String, _ pattern: String) -> Bool { s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
    private static let filler: Set<String> = ["the","and","for","with","that","this","need","have","want","finish","study","work","some","get","about","from","into","them","then","done","did","just","please","gonna","going"]
    private func words(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    func match(_ text: String, in tasks: [Todo], includeDone: Bool = false) -> Int? {
        let w = words(text)
        return tasks.firstIndex { t in
            guard includeDone || !t.done else { return false }
            let k = words(t.title).filter { $0.count > 2 && !Self.filler.contains($0) }
            return (k.isEmpty ? words(t.title) : k).contains { a in w.contains { b in b == a || (a.count > 3 && b.count > 3 && (a.hasPrefix(b) || b.hasPrefix(a))) } }
        }
    }

    /// A break: yes if they've finished something and nothing is pressing.
    static func rest(_ day: DaySense) -> Verdict {
        if let no = day.noBreak { return .init(decision: .refuse, line: no) }
        return .init(decision: .open, line: "You earned a short one.", minutes: 5, reason: "A short break", isBreak: true)
    }
    func verdict(_ p: Plea) -> Verdict {
        let m = p.message.replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines), n = words(m).count
        let hit = match(m, in: p.tasks), day = DaySense(p: p), next = day.next?.title ?? ""

        if let r = m.range(of: #"^(please\s+)?(add|i also (have|need) to|also( i)?( have| need)?( to)?)\s+"#, options: [.regularExpression, .caseInsensitive]) {
            let rest = String(m[r.upperBound...])
            if !rest.isEmpty { return .init(decision: .chat, line: "Added.", added: [rest]) }
        }
        if let r = m.range(of: #"^(please\s+)?(remove|delete|take off)\s+"#, options: [.regularExpression, .caseInsensitive]) {
            if let i = match(String(m[r.upperBound...]), in: p.tasks, includeDone: true) { return .init(decision: .chat, line: "\(quoted(p.tasks[i].title)) is off the list.", removed: [i + 1]) }
            return .init(decision: .chat, line: "That’s not on the list.")
        }
        let wantsBreak = has(m, #"\bbreak\b"#)
        if hit != nil, !wantsBreak, has(m, #"\b(finished|did|done|completed)\b.*\b(half|part|some|most|almost)\b|\b(half|almost|mostly|nearly) (done|finished|through)\b"#) {
            return .init(decision: .chat, line: "Good start. Come back when it’s all done.")
        }
        if !(wantsBreak && p.doneCount > p.breaksTaken), has(m, #"\b(finished|completed|submitted|handed in|turned in|i did|i'?m done|is done|done with|all done|just did)\b|\bdone[.!]*$"#),
           !has(m, #"\b(not|haven'?t|didn'?t|isn'?t|almost|half|part of|some of|mostly|nearly|when|once|after|until|before|if)\b"#) {
            if let i = hit { return .init(decision: .chat, line: "Nice.", finished: [i + 1]) }
            return .init(decision: .chat, line: "Which one? Tick it off below.")
        }
        if has(m, #"\b(fuck\w*|shit|bitch|stupid|dumb|idiot|hate you|stfu|suck)\b"#) { return .init(decision: .refuse, line: "Rough day? Still no.") }
        if p.appOut { return .init(decision: .chat, line: "Clock’s ticking.") }
        if has(m, #"^(hi|hey|hello|yo|sup|who are you)\b"#), n < 4 { return .init(decision: .chat, line: "Hey. I hold the keys.") }
        if has(m, #"^why\b|\bgood reason\b|what counts"#), n < 9 { return .init(decision: .chat, line: "Something on your list, or someone who needs you.") }
        if has(m, #"\bhow long\b"#) { return .init(decision: .chat, line: "Depends on your day. The more you’ve got left, the less you get.") }
        if has(m, #"^(ok|okay|fine|thanks|thank you|thx|alright|k|ok fine|cool)[.!]*$"#) { return .init(decision: .chat, line: "Go on, then. I’ll be here.") }
        if !p.appChosen { return .init(decision: .ask, line: "Which one? Tap a cell.") }

        if hit != nil, has(m, #"\b(do(n'?| no)t (want|wanna|feel)|not (doing|gonna|going to)|procrastinat\w*|avoid\w*|instead of|after|later|wanna see|skip\w*)\b"#) {
            return .init(decision: .refuse, line: "That’s a reason to do it, not skip it.")
        }
        if hit == nil, has(m, #"\b(break|tired|exhausted|worked (for|all)|rest)\b"#), !has(m, #"\bnot (even )?(tired|exhausted)"#) {
            return Self.rest(day)
        }
        if has(m, #"\b(bored|boring|scroll\w*|idk|dunno|nothing|for fun|feel like|because i want|kill time|wanna see|procrastinat\w*|lol|lmao|memes?|just want)\b"#) {
            if day.noBreak == nil, !has(m, #"\b(procrastinat\w*|nothing)\b"#) { return Self.rest(day) }
            if day.earned, let no = day.noBreak { return .init(decision: .refuse, line: no) }
            let f = quoted(next)
            return .init(decision: .refuse, line: ["Nope. \(f) first.", "You’re still here. So is \(f).", "Good try. No.", "Ten minutes on \(f), then we talk."][p.refusals % 4])
        }
        if n >= 3, let i = hit { return .init(decision: .open, line: "For \(quoted(p.tasks[i].title))? Okay.", minutes: 10, reason: p.tasks[i].title) }
        if n >= 4, has(m, #"\b(reply|message|dm|send|sent|post|class|homework|project|tutorial|learn|how to|team|coach|client|teacher|professor|prof|boss|mom|dad|assignment|exam|midterm|quiz|recipe|directions|address|interview|job|group|partner|roommate|meeting|crash course|lecture|notes|email|ta|sublet|apartment|apply|application|register|sign up)\b"#) {
            return .init(decision: .open, line: "Fair enough.", minutes: 10, reason: short(m, 40))
        }
        return .init(decision: .ask, line: ["Too vague. What will you do on \(p.app ?? "it")?", "Still vague. Name the exact thing.", "Give me one real thing you’d look up."][p.vague % 3])
    }
}
