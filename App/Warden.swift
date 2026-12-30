import FamilyControls
import Foundation
import ManagedSettings
import SwiftUI

/// The rules of the place: tasks, talking, who gets out and for how long.
@MainActor @Observable
final class Warden {
    enum Step: String, Codable { case setup, plan, idle, open }
    struct Saved: Codable {
        var apps: [GuardedApp] = [], tasks: [Todo] = [], day = "", openID: String?, end: Date?, reason = "", breaks = 0, goals = "", palette = "brick", night = false
        var used: Int?
        /// Saved since Brick became the main look. Before that, green was only the default, so it moves over once.
        var brick: Bool?
        var met: Bool?, avoids: String?, history: [DayRecord]?, log: [DayRecord.Opened]?
    }

    let stage = Stage()
    private(set) var apps: [GuardedApp] = []
    private(set) var tasks: [Todo] = []
    private(set) var step = Step.setup
    private(set) var openID: String?
    private(set) var end: Date?
    private(set) var reason = ""
    private(set) var selected: String?
    private(set) var line = ""
    private(set) var lineShown = true
    private(set) var mine = ""
    private(set) var busy = false
    private(set) var adding = false
    private(set) var offDuty = false
    private(set) var undoable: (Int, Todo)?
    var goals = "" { didSet { save() } }
    /// What they always put off, in their words.
    var avoids = "" { didSet { save() } }
    private(set) var history: [DayRecord] = []
    var met = false              // he has asked his opening questions
    enum Intro { case goals, avoids }
    private(set) var intro: Intro?
    private(set) var leftover: [Todo] = []
    private var log: [DayRecord.Opened] = []
    var paletteID = "brick" { didSet { save() } }
    var night = false { didSet { save() } }
    var draft = ""
    var focusAsked = 0          // bumped when the text box should take focus

    private var day = ""
    private var breaks = 0
    private var used = 0         // minutes handed out today
    private var opened: Date?
    private var offer: (app: String, minutes: Int, reason: String)?   // the smaller time he'd accept
    private var timing = false   // he just asked whether anything has a set time
    private var refusals = 0
    private var vague = 0
    private var chat: [ChatLine] = []
    private var proving: UUID?   // the last unfinished task, ticked but not yet explained
    private var queued: (() -> Void)?
    private var pending: String?
    private var turn = 0
    private var flow: Task<Void, Never>?
    private var moodReset: Task<Void, Never>?
    private var undoTimer: Task<Void, Never>?
    private let judge: Judge
    private let store: UserDefaults
    var now: () -> Date = { .now }
    /// Asks an AI how long something takes, when common words don't say.
    var sizer: ((String) async -> Int?)?

    init(judge: Judge = JudgePanel.standard(), store: UserDefaults = Shared.defaults) {
        self.judge = judge; self.store = store
    }

    var tones: Tones { Palette.tones(paletteID, night: night) }
    var left: [Todo] { tasks.filter { !$0.done } }
    var openApp: GuardedApp? { apps.first { $0.id == openID } }
    var selectedApp: GuardedApp? { apps.first { $0.id == selected } }
    /// Is the text box for asking to get an app out?
    var asking: Bool { selected != nil && proving == nil && intro == nil && step != .plan && !timing && !adding }
    var placeholder: String {
        if proving != nil { return "I finished..." }
        if intro == .goals { return "Get an internship" }
        if intro == .avoids { return "Laundry, writing" }
        if step == .plan, !leftover.isEmpty { return "Yes, and gym at 6" }
        if step == .plan { return "Essay by 5, gym at 6" }
        if timing { return "Essay is due at 5" }
        if adding { return "Laundry" }
        if selected != nil { return "I need \(selectedApp?.name.map { short($0, 14) } ?? "it") to..." }
        return "Talk to the guard"
    }

    // MARK: Start, save, new day

    func start() {
        let s = store.data(forKey: "warden").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        goals = s.goals; paletteID = s.brick == nil && s.palette == "moss" ? "brick" : s.palette; night = s.night
        apps = s.apps; day = s.day; reason = s.reason; breaks = s.breaks; used = s.used ?? 0
        avoids = s.avoids ?? ""; history = s.history ?? []; log = s.log ?? []; met = s.met ?? false
        if apps.isEmpty { step = .setup; say("New here? Pick who I’m locking up."); return }
        guard s.day == Day.key(now()), !s.tasks.isEmpty else { tasks = s.tasks; newDay(); return }
        tasks = s.tasks; step = .idle
        for a in apps { stage.cells[a.id] = .init() }
        if let id = s.openID, apps.contains(where: { $0.id == id }), s.end.map({ $0 > now() }) ?? s.tasks.allSatisfy(\.done) {
            openID = id; end = s.end; step = .open
            stage.cells[id] = .init(bar: 1, locked: false, out: true)
        }
        if left.isEmpty { rest() } else { say(step == .open ? "Clock’s ticking." : "Back again? \(left.count) to go.") }
        sync()
    }

    func save() {
        let s = Saved(apps: apps, tasks: tasks, day: day, openID: step == .open ? openID : nil, end: end, reason: reason, breaks: breaks, goals: goals, palette: paletteID, night: night, used: used, brick: true, met: met, avoids: avoids, history: history, log: log)
        store.set(try? JSONEncoder().encode(s), forKey: "warden")
    }
    /// Saves, and makes the phone's real locks match.
    private func sync() {
        save()
        Blocker.update(apps: apps, open: step == .open ? openApp : nil, until: end, offDuty: offDuty, day: Day.key(now()), planned: !tasks.isEmpty, next: sense.next?.title, palette: paletteID, night: night)
    }

    private var sense: DaySense { DaySense(p: Plea(message: "", app: nil, appChosen: false, tasks: tasks, avoids: avoids, breaksTaken: breaks, usedMinutes: used, time: now())) }

    func newDay() {
        remember()
        timing = false; opened = nil; offer = nil
        flow?.cancel(); turn += 1; undoTimer?.cancel(); moodReset?.cancel()
        busy = false; queued = nil; pending = nil; undoable = nil; proving = nil; adding = false; offDuty = false
        tasks = []; chat = []; mine = ""; draft = ""; selected = nil; openID = nil; end = nil; reason = ""; breaks = 0; refusals = 0; vague = 0
        day = Day.key(now()); stage.clear()
        for a in apps { stage.cells[a.id] = .init() }
        step = apps.isEmpty ? .setup : .plan
        let h = Calendar.current.component(.hour, from: now())
        let hello = "\(h < 5 || h >= 18 ? "Evening" : h < 12 ? "Morning" : "Hey")."
        if apps.isEmpty { say("New here? Pick who I’m locking up.") }
        else if !met { intro = .goals; say("Before I start. What are you working toward?") }
        else { say("\(hello) \(askDay)") }
        sync()
    }

    /// Files the day away before the list is cleared, and keeps what wasn't finished.
    private func remember() {
        let today = Day.key(now()), sameDay = day == today
        if !tasks.isEmpty {
            history.removeAll { $0.day == day }
            history.append(DayRecord(day: day, done: tasks.filter(\.done).map(\.title), left: left, opened: log))
            history = Array(history.suffix(DayRecord.kept))
            leftover = left.map { t in
                var n = Todo(title: t.title); n.minutes = t.minutes; n.sizeSaid = t.sizeSaid
                if sameDay { n.at = t.at; n.until = t.until; n.isEvent = t.isEvent; n.daysCarried = t.daysCarried } else { n.daysCarried = (t.daysCarried ?? 0) + 1 }
                return n
            }
        }
        if !sameDay { used = 0; log = [] }
        intro = nil
    }
    private var askDay: String {
        guard let t = leftover.first else { return "What’s on today, and by when?" }
        let more = leftover.count - 1
        return "You didn’t finish \(quoted(t.title))\(more > 0 ? " and \(more) more" : ""). Still on? What else?"
    }
    func forget() { history = []; log = []; avoids = ""; goals = ""; leftover = []; met = false; for i in tasks.indices { tasks[i].daysCarried = nil }; sync() }

    private func answerIntro(_ q: Intro, _ text: String) {
        let skip = noTimes(text) || text.range(of: #"^\s*(skip|idk|dunno|pass)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        mood(.yes, for: 1.2)
        switch q {
        case .goals: if !skip { goals = String(text.prefix(200)) }; intro = .avoids; say("\(skip ? "Fine." : "Good one.") What do you always put off?")
        case .avoids: if !skip { avoids = String(text.prefix(200)) }; intro = nil; met = true; say("\(skip ? "We’ll see." : "I’ll remember that.") \(askDay)"); sync()
        }
        focusAsked += 1
    }

    func setApps(_ new: [GuardedApp]) {
        let first = apps.isEmpty
        apps = new
        for a in new where stage.cells[a.id] == nil { stage.cells[a.id] = .init(bar: offDuty ? 1 : 0, locked: !offDuty) }
        for k in stage.cells.keys where !new.contains(where: { $0.id == k }) { stage.cells[k] = nil }
        if let o = openID, !new.contains(where: { $0.id == o }) { openID = nil; end = nil; if step == .open { step = .idle } }
        if let s = selected, !new.contains(where: { $0.id == s }) { selected = nil }
        if new.isEmpty || first || tasks.isEmpty { newDay() } else { sync() }
    }

    /// Called whenever the app comes to the front.
    func wokeUp() {
        guard step != .setup else { return }
        if day != Day.key(now()) { newDay() }
        tick()
        if let asked = Shared.askedFor { Shared.askedFor = nil; if let a = apps.first(where: { $0.matches(asked) }) { tap(a.id) } }
    }

    func tick() { if step == .open, let end, end <= now(), !busy { bringBack("Time’s up. Back inside.") } }

    // MARK: Talking

    private func say(_ s: String) { line = s; lineShown = true; chat.append(.init(who: .him, text: s)); if chat.count > 24 { chat.removeFirst(chat.count - 24) } }
    private func hush() { lineShown = false; mine = "" }
    private func mood(_ m: Stage.Mood, for seconds: Double? = nil) {
        stage.mood = m; moodReset?.cancel()
        if let seconds { moodReset = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled, stage.mood == m { stage.mood = .flat } } }
    }
    private func run(_ body: @escaping () async throws -> Void) {
        busy = true; turn += 1
        let mine = turn
        // One action can start another (a verdict starts a release). Only the latest one ends the busy state.
        flow = Task { try? await body(); if !Task.isCancelled, mine == turn { busy = false; let q = queued; queued = nil; q?() } }
    }

    func tap(_ id: String) {
        guard let i = apps.firstIndex(where: { $0.id == id }) else { return }
        if busy { queued = { [weak self] in self?.tap(id) }; return }
        mine = ""; adding = false; proving = nil; timing = false; offer = nil
        switch step {
        case .setup: return
        case .plan: mood(.ask); say(intro == .goals ? "First, what are you working toward?" : intro == .avoids ? "First, what do you always put off?" : "First, what do you have to do today?"); focusAsked += 1
        case .open: say(openID == id ? "That one’s already out." : "One at a time.")
        case .idle:
            if selected != id { draft = "" }
            selected = id; vague = 0
            if offDuty { release(i, minutes: 0, line: nil, why: ""); return }
            if let p = pending { pending = nil; ask(p); return }
            mood(.ask); say("\(apps[i].name.map { short($0, 18) } ?? "This one")? Why?"); focusAsked += 1
        }
    }

    func send(_ raw: String) {
        let text = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard !text.isEmpty else { return }
        if busy { let wasAdding = adding; adding = false; queued = { [weak self] in self?.adding = wasAdding; self?.send(text) }; return }
        mine = ""
        if step == .setup { return }
        if let q = intro { answerIntro(q, text); return }
        if step == .plan { plan(text); return }
        if let id = proving { prove(id, text); return }
        if adding { adding = false; add(DayReader.split(text)); return }
        if timing { timing = false; if noTimes(text) { mood(.yes, for: 1.2); say("Okay. They stay in till it’s done."); return } }
        if let o = offer {
            offer = nil
            let yes = text.range(of: #"^\s*(ok|okay|k|fine|deal|sure|yes|yeah|yea|yep|alright|bet|ok fine)\b"#, options: [.regularExpression, .caseInsensitive]) != nil && text.split(separator: " ").count <= 5
            let less = DayReader.minutesAsked(text).map { $0 <= o.minutes }
            if less ?? yes, step == .idle, selected == o.app, let i = apps.firstIndex(where: { $0.id == o.app }) {
                mine = text; release(i, minutes: min(o.minutes, DayReader.minutesAsked(text) ?? o.minutes), line: "Deal.", why: o.reason); return
            }
        }
        if setTimes(text) { return }
        ask(text)
    }

    private func plan(_ raw: String) {
        var text = raw, kept: [Todo] = []
        if !leftover.isEmpty {
            func lead(_ words: String) -> Range<String.Index>? { raw.range(of: "^\\s*(" + words + ")\\b[\\s,.!]*(and\\b|also\\b|plus\\b|but\\b|just\\b)?\\s*", options: [.regularExpression, .caseInsensitive]) }
            if let r = lead("no|nope|nah|not anymore|did it|done") {
                text = String(raw[r.upperBound...]); leftover = []
                if text.isEmpty { mood(.ask); say("Okay, that’s gone. So what’s on today?"); return }
            } else {
                if let r = lead("yes|yeah|yep|yup|yea|still on|still|both|all of it|all|ok|okay|sure") { text = String(raw[r.upperBound...]) }
                kept = leftover
            }
        }
        // Something they typed again isn't added twice; its new time wins.
        var items = DayReader.split(text).filter { !Self.clean($0).isEmpty }
        items.removeAll { part in
            guard let i = RuleJudge().match(part, in: kept) else { return false }
            let t = DayReader.todo(part, now: now()); if t.at != nil { kept[i].at = t.at; kept[i].until = t.until; kept[i].isEvent = t.isEvent }; if t.minutes != nil { kept[i].minutes = t.minutes; kept[i].sizeSaid = true }
            return true
        }
        if !kept.isEmpty {
            leftover = []; tasks = Array(kept.prefix(Verdict.maxTasks)); step = .idle; Checkin.done()
            let old = tasks[0], n = (old.daysCarried ?? 0) + 1, line = n > 1 ? "\(quoted(old.title)) is on day \(DayReader.spell(n)). Let’s end that." : "Okay. \(quoted(old.title)) stays."
            if items.isEmpty { mood(.yes, for: 1.5); say(line); sync(); sizeUp() } else { add(items, line: line) }
            return
        }
        planFresh(text)
    }
    private func planFresh(_ text: String) {
        let items = DayReader.split(text).map(Self.clean).filter { !$0.isEmpty }
        if items.isEmpty || (items.count == 1 && items[0].range(of: #"^(nothing|none|no|idk|nah|n/a|nothing really)$"#, options: [.regularExpression, .caseInsensitive]) != nil) {
            mood(.ask); say("Nothing at all? Give me one thing."); return
        }
        step = .idle; add(items, fresh: true)
        Checkin.done()
    }
    private func sizeUp() {
        guard let sizer else { return }
        for t in tasks where !t.done && t.minutes == nil && t.until == nil && TaskSize.common(t.title) == nil {
            Task { if let m = await sizer(t.title), let i = tasks.firstIndex(where: { $0.id == t.id }), tasks[i].minutes == nil { tasks[i].minutes = m; sync() } }
        }
    }
    private func noTimes(_ s: String) -> Bool { s.range(of: #"^\s*(no|nope|nah|none|nothing|not really|n/a|whenever|anytime)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
    /// "essay is due at 5" puts a time on something already on the list.
    private func setTimes(_ text: String) -> Bool {
        var hit: [Int] = []
        for part in DayReader.split(text) {
            let t = DayReader.todo(part, now: now())
            guard t.at != nil || t.minutes != nil, selected == nil || part.range(of: #"\b(due|takes?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil,
                  let i = RuleJudge().match(part, in: tasks) ?? (left.count == 1 ? tasks.firstIndex { !$0.done } : nil) else { continue }
            if let at = t.at { tasks[i].at = at; tasks[i].until = t.until; tasks[i].isEvent = t.isEvent }
            if let m = t.minutes { tasks[i].minutes = m; tasks[i].sizeSaid = true }
            hit.append(i)
        }
        guard let i = hit.first else { return false }
        mood(.yes, for: 1.2); say(hit.count > 1 ? "Noted. I’ll watch the clock." : "\(quoted(tasks[i].title)), \(tasks[i].detail). Noted."); sync(); return true
    }
    static func clean(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"^(and\s+)?(i\s+)?(also\s+)?(have to|need to|gotta|got to|must|should)\s+|[.!]+$"#, with: "", options: [.regularExpression, .caseInsensitive])
        return String((t.prefix(1).uppercased() + t.dropFirst()).prefix(80))
    }

    private func add(_ items: [String], fresh: Bool = false, line custom: String? = nil) {
        let room = Verdict.maxTasks - tasks.count, extra = items.dropFirst(max(0, room))
        tasks += items.prefix(max(0, room)).map { var t = DayReader.todo($0, now: now()); t.title = Self.clean(t.title); return t }
        timing = fresh && !tasks.contains { $0.at != nil }
        if items.count > extra.count { let back = wake(); mood(.yes, for: 1.5); Task { try? await stage.cheer() }
            say(back ?? (extra.first.map { "Six is plenty. I left off \(quoted($0))." } ?? custom ?? (fresh ? (timing ? "Got it. Any set times, or anything huge?" : sense.load == .swamped ? "\(DaySense.hours(sense.workLeft).capitalizedFirst) of work. Full day." : "Got it. I’ll watch the clock.") : "Added. \(left.count) to go."))) }
        else { say("Six is plenty for one day.") }
        sync(); sizeUp()
    }

    /// Puts the question to the judge and acts on the answer.
    private func ask(_ text: String) {
        mine = text; mood(.think); say("Hmm."); chat.removeLast()
        let plea = Plea(message: text, app: selectedApp?.name, appChosen: selected != nil, appOut: step == .open, tasks: tasks, goals: goals, avoids: avoids, history: history, chat: chat, refusals: refusals, vague: vague, breaksTaken: breaks, usedMinutes: used, time: now())
        chat.append(.init(who: .me, text: text))
        run { [self] in
            let t0 = Date()
            let v = (try? await judge.decide(plea))?.checked(for: plea) ?? RuleJudge().verdict(plea).checked(for: plea)
            try await stage.pause(max(0, 700 - Date().timeIntervalSince(t0) * 1000))
            // The list may have changed while he was thinking.
            guard tasks.map(\.id) == plea.tasks.map(\.id), tasks.map(\.done) == plea.tasks.map(\.done) else {
                mood(.flat); if left.isEmpty { settleDown() } else { say("Hang on, your list changed. Say that again?") }; return
            }
            carryOut(v, text, plea)
        }
    }

    private func carryOut(_ v: Verdict, _ text: String, _ plea: Plea) {
        let ids = tasks.map(\.id)
        var changed = false
        for n in v.finished { if let i = tasks.firstIndex(where: { $0.id == ids[n - 1] }), !tasks[i].done { tasks[i].done = true; changed = true } }
        for n in v.removed where tasks.count > 1 { tasks.removeAll { $0.id == ids[n - 1] }; changed = true }
        if !v.removed.isEmpty, !changed { mood(.ask); say("That’s your only one. Add another first."); return }
        if left.isEmpty, changed { settleDown(); return }
        if !v.finished.isEmpty { mood(.yes, for: 1.2); say("Nice. \(remaining)"); sync(); return }
        if !v.added.isEmpty { add(v.added); return }
        if changed { sync() }
        switch v.decision {
        case .open:
            guard step == .idle, let id = selected, let i = apps.firstIndex(where: { $0.id == id }) else { say(v.line); return }
            if v.isBreak { breaks = tasks.count - left.count }
            queued = nil
            release(i, minutes: v.minutes, line: v.line, why: v.reason, note: DaySense(p: plea).note(minutes: v.minutes))
        case .refuse:
            if let m = v.offer, let s = selected { offer = (s, m, v.reason) }
            refusals += 1; mood(.no, for: 1.5); stage.shakeUntil = .now.addingTimeInterval(0.5); if let s = selected { stage.rattle(s, 0.45) }; say(v.line)
        case .ask:
            vague += 1; if selected == nil { pending = text }; mood(.ask); say(v.line)
        case .chat: mood(.yes, for: 1.2); say(v.line)
        }
    }
    private var remaining: String { left.count == 1 ? "\(quoted(left[0].title)) is left." : "\(left.count) to go." }

    // MARK: The list

    func startAdding() { proving = nil; adding = true; selected = nil; draft = ""; mine = ""; if !busy { say("What else?") }; focusAsked += 1 }

    func toggle(_ id: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        mine = ""; proving = nil
        if tasks[i].done {
            tasks[i].done = false
            let back = wake(); if !busy { say(back ?? "Okay, back on the list.") }; sync(); return
        }
        // The last tick opens everything, so he asks first.
        if left.count == 1 {
            guard !busy else { return }
            proving = id; adding = false; mood(.ask); say("That’s everything? What did you get done?"); focusAsked += 1; return
        }
        tasks[i].done = true; sync()
        guard !busy else { return }
        mood(.yes, for: 1.2); Task { try? await stage.cheer() }
        say("Nice. \(remaining)\(selectedApp.map { a in a.name.map { " So, \(short($0, 14))?" } ?? "" } ?? "")")
    }
    private func prove(_ id: UUID, _ text: String) {
        let n = text.split { !$0.isLetter && !$0.isNumber }.count
        if text.range(of: #"\b(nothing|idk|dunno|not really|haven'?t|didn'?t|not yet|lol|jk)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { proving = nil; mood(.no, for: 1.5); say("Honest, at least. Come back when it’s done."); return }
        guard n >= 3 else { mine = text; mood(.ask); say("Give me one detail."); return }
        proving = nil
        if let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].done = true }
        settleDown()
    }

    func remove(_ id: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        proving = nil
        guard tasks.count > 1 else { if !busy { mood(.ask); say("That’s your only one. Add another first.") }; return }
        // Deleting the last open task would be a way around him.
        if !tasks[i].done, left.count == 1 { if !busy { mood(.no, for: 1.5); say("Nice try. Finish it or swap it.") }; return }
        let t = tasks.remove(at: i); undoable = (i, t)
        undoTimer?.cancel(); undoTimer = Task { try? await Task.sleep(for: .seconds(5)); if !Task.isCancelled { undoable = nil } }
        if !busy { say("\(quoted(t.title)) is off the list.") }
        sync()
    }
    func undo() {
        guard let (i, t) = undoable else { return }
        undoable = nil; tasks.insert(t, at: min(i, tasks.count))
        let back = t.done ? nil : wake(); if !busy { say(back ?? "\(quoted(t.title)) is back.") }; sync()
    }

    // MARK: Opening and locking

    private func release(_ i: Int, minutes: Int, line said: String?, why: String, note: String? = nil) {
        let app = apps[i], free = minutes == 0
        if let said { mood(.yes); say(said) }
        run { [self] in
            try await stage.release(app.id, index: i, reading: min(2600, 700 + Double(said?.count ?? 0) * 28), free: free, hush: hush)
            openID = app.id; selected = nil; step = .open; mood(.flat)
            let cameBack = free && !left.isEmpty
            reason = cameBack ? "Back on the clock" : why
            opened = now()
            end = free && !cameBack ? nil : now().addingTimeInterval(Double(free ? 10 : minutes) * 60)
            sync()
            if left.isEmpty { if !offDuty { settleDown() } else { lineShown = true } }
            else if cameBack { say(backToWork(app)) }
            else { say(note.map { "\(Self.spell(minutes)). \($0)" } ?? (minutes <= 5 ? "\(Self.spell(minutes)). Then we work." : "\(Self.spell(minutes)). Make it count.")) }
        }
    }
    static func spell(_ n: Int) -> String {
        let s = DayReader.spell(n)
        return s.prefix(1).uppercased() + s.dropFirst() + (n == 1 ? " minute" : " minutes")
    }
    private func backToWork(_ a: GuardedApp) -> String { "Back to work. Ten minutes left\(a.name.map { " on \(short($0, 14))" } ?? "")." }

    func lockUp() { if !busy, step == .open { bringBack(end == nil ? nil : "Early? Respect.") } }
    #if DEMO
    func skipAhead() { if step == .open, end != nil { end = now(); tick() } }
    #endif

    private func bringBack(_ said: String?) {
        guard let id = openID, let i = apps.firstIndex(where: { $0.id == id }) else { return }
        // Really lock first; the walk back is only for show.
        if let o = opened, end != nil { let m = max(1, Int((min(now(), end!).timeIntervalSince(o) / 60).rounded())); used += m; log.append(.init(app: apps[i].name, minutes: m, why: reason)) }
        opened = nil; openID = nil; end = nil; reason = ""; step = .idle; proving = nil; sync()
        mood(.flat); if let said { say(said) }
        run { [self] in
            try await stage.bringBack(id, index: i, lock: { !self.offDuty }, hush: hush)
            if left.isEmpty { if offDuty { say("Anything else? Help yourself.") } else { settleDown() } }
            else { say("Locked. \(quoted(sense.next?.title ?? left[0].title)) next?") }
        }
    }

    /// Everything's done: he sits down and every cell opens.
    private func settleDown() { rest(); sync() }
    private func rest() {
        guard !offDuty else { return }
        offDuty = true; selected = nil; adding = false; proving = nil; mood(.yes)
        if step == .open { end = nil; reason = "No timer. You earned it." }
        say("All done. Go enjoy it.")
        for a in apps where a.id != openID { stage.cells[a.id, default: .init()].locked = false; Task { try? await stage.bars(a.id, to: offDuty ? 1 : 0, ms: 350) } }
        Task { try? await stage.walk(to: 53, speed: 60); if offDuty { stage.sitting = true; mood(.flat) } }
    }
    /// A task came back. Returns what he says if an app is out without a timer.
    private func wake() -> String? {
        guard offDuty, !left.isEmpty else { return nil }
        offDuty = false; stage.sitting = false; mood(.flat)
        for a in apps where a.id != openID && stage.cells[a.id]?.out != true {
            stage.cells[a.id, default: .init()].locked = true
            Task { try? await stage.bars(a.id, to: 0, ms: 250); try? await Task.sleep(for: .milliseconds(400)); if !offDuty, stage.cells[a.id]?.locked == true { stage.cells[a.id]?.bar = 0 } }
        }
        if step == .open, end == nil, let a = openApp { end = now().addingTimeInterval(600); reason = "Back on the clock"; return backToWork(a) }
        return nil
    }

    /// Now and then he paces.
    func patrol() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(.random(in: 6...11)))
            guard !stage.still, !busy, !offDuty, selected == nil, draft.isEmpty, stage.mood == .flat, step != .setup else { continue }
            let x = Double.random(in: 45...max(46, Double(stage.W - 62)))
            let t0 = stage.gx, dur = abs(x - t0) / 15
            stage.dir = x < t0 ? -1 : 1; stage.walking = true; stage.fast = false
            let s = Date()
            while !Task.isCancelled, !busy, !offDuty, Date().timeIntervalSince(s) < dur { stage.gx = t0 + (x - t0) * Date().timeIntervalSince(s) / dur; try? await Task.sleep(for: .milliseconds(16)) }
            if !busy { stage.walking = false }
        }
    }
}
