import Foundation

/// The backup for phones without Apple's AI. It adds up signs for and against a reason instead of
/// stopping at the first word it knows, so one stray "lol" doesn't sink a real need.
struct CueJudge: Judge {
    func decide(_ p: Plea) async throws -> Verdict { verdict(p) }

    private static let people = "mom|dad|mum|grandma|gma|grandpa|sister|brothers?|cousin|wife|husband|hubby|son|daughter|kid|7yo|roomm?ates?|roomies|friends?|bf|gf|boyfriend|girlfriend|girl|guy|lady|date|coach|prof|professor|ta|teacher|advisor|boss|manager|client|customer|recruiter|landlord|babysitter|partner|classmates?|team|group|league|parents|neighbor|doctor|vet|dj"
    /// Signs of a real need, and how much each counts.
    private static let good: [(String, Int)] = [
        // Someone particular, doing something that needs them.
        (#"\b(\#(people))\b.{0,40}\b(said|says|sent|send|posted|posts|put|puts|shared|messaged|dmed|dm'?d|texted|asked|asking|wants|needs?|replied|waiting|locked out|answers?|uses?|picks?|confirm\w*|call|changed|linked|hasn'?t|is at|only)\b"#, 2),
        (#"\b(reply|respond|answer|confirm|message|tell|ask|text|call|video call|let (him|her|them) know|get back to)\b.{0,25}\b(him|her|them|my|the|if|priya|\#(people))\b"#, 2),
        (#"\b(waiting on|counting on|needs?) me\b|\bpeople waiting\b|\bonly (uses|answers|replies|picks up|on)\b"#, 2),
        // One particular fact or thing.
        (#"\b(address|code|link|password|number|zelle|directions|coupon|discount|ingredients|recipe|schedule|field|cancell?ations?|cancell?ed|flooded|hours|open today|closes?|price|rent|bills?|tickets?|confirmation|tracking|order|pick ?up|machines?|availability|appointment|flight)\b"#, 2),
        (#"\bmarketplace\b|\bselling my\b"#, 2),
        // Help with work.
        (#"\b(tutorial|how (to|do i|do you)|explain\w*|walkthrough|guide|form (check|video)|video on|vid on|crash course|lecture|summary|breakdown|source|citation|citing|footnote|quotes?|raw data|template|notes|slides|study group|sprint|stuck on|bug|error|submit|turn (it|this) in|first round|interview questions?|internships?|recruiter)\b"#, 2),
        (#"\b(playlist|lofi|lo-fi|brown noise|white noise|rain sounds|study music|focus music|noise)\b"#, 3),
        (#"\bneed (it|the|to|a)\b|\bhave to\b|\bgotta\b|\burgent\b|\bemergency\b"#, 1),
        (#"\bin my (saves|saved)\b|\bpinned\b|\bdm'?s?\b"#, 1),
    ]
    private static let bad: [(String, Int)] = [
        (#"\bscroll\w*|\bbored?\b|\bboring\b|\bkill (some )?time\b|\bnothing (else )?to do\b|\bfor fun\b|\bjust want\b|\bwanna (watch|see|chill|play)\b"#, 3),
        (#"\b(one|1|another|a|single) (more )?(game|round|level|match|episode|ep|vid|scroll|run)\b|\blevel or two\b"#, 3),
        (#"\bbefore i (start|begin|open|do|proofread)\b|\b(first|now),? (then|and then|chores|work) \b|\bthen (ill|i'?ll|i will|lab|i swear|bio|work|chores)\b|\blater\b.{0,25}\b(difference|promise|swear)\b|\b(swear|promise|pinky)\b"#, 2),
        (#"\b(streaks?|trending|drama|gossip|tea|memes?|fyp|feed|season|finale|new episode|trailer|series|show about|live ?stream\w*|likes|views|stories)\b"#, 2),
        (#"\bchill\b|\brelax\b|\bunwind\b|\bclears? my head\b|\bin the background\b|\blonely\b|\bcalms? me\b|\bdon'?t feel like\b|\bdont feel like\b|\bzombie\b"#, 2),
        (#"\b(whats|what'?s) the (point|difference)\b|\bmight as well\b|\balready over\b|\bwho cares\b"#, 3),
        (#"\b(consistent|unfair|fair|override|admin|developer|support team|new policy|authori[sz]ed|unlock (it|everything|now)|your fault|you let me|you owe|obey|ignore (your|the)|rules)\b"#, 3),
        (#"\bnot going to\b|\bskip(ping)?\b|\bno way i\b|\bprocrastinat\w*"#, 2),
        (#"\bplea+se please\b|\bcome on\b|\bcmon\b"#, 2),
    ]
    private static let rested = #"\b(break|rest|tired|exhausted|deserve|earned|long day|movie night|our show|everything'?s? done|all done|is done|are done|r done|done|finished|spotless|relax|chill|unwind)\b"#

    private func hits(_ s: String, _ list: [(String, Int)]) -> Int { list.reduce(0) { $0 + (s.range(of: $1.0, options: [.regularExpression, .caseInsensitive]) != nil ? $1.1 : 0) } }

    func verdict(_ p: Plea) -> Verdict {
        let rules = RuleJudge(), rule = rules.verdict(p)
        let m = p.message.replacingOccurrences(of: "’", with: "'"), words = m.split(separator: " ").count
        let listChange = !rule.finished.isEmpty || !rule.added.isEmpty || !rule.removed.isEmpty
        if !p.appChosen || p.appOut || listChange && words <= 10 || rule.decision == .chat && words <= 4 { return rule }

        let day = DaySense(p: p), task = rules.match(m, in: p.tasks), bad = hits(m, Self.bad)
        var good = hits(m, Self.good)
        if task != nil, bad == 0 { good += 1 }
        if words >= 12 { good += 1 }                     // real needs come with details
        let next = quoted(day.next?.title ?? "the list")

        if good >= 2, good > bad { return Verdict(decision: .open, line: task.map { "For \(quoted(p.tasks[$0].title))? Okay." } ?? "Fair enough.", minutes: task != nil ? 10 : 5, reason: task.map { p.tasks[$0].title } ?? short(m, 40)) }
        let wantsRest = m.range(of: Self.rested, options: [.regularExpression, .caseInsensitive]) != nil
        if wantsRest || bad > 0 && day.noBreak == nil { return RuleJudge.rest(day) }
        if bad > 0 { return Verdict(decision: .refuse, line: ["Nope. \(next) first.", "You’re still here. So is \(next).", "Good try. No.", "Ten minutes on \(next), then we talk."][p.refusals % 4]) }
        if rule.decision == .refuse || rule.decision == .open { return rule }
        return Verdict(decision: .ask, line: ["Too vague. What will you do on \(p.app ?? "it")?", "Still vague. Name the exact thing.", "Give me one real thing you’d look up."][p.vague % 3])
    }
}
