@testable import GuardDemo
import XCTest

final class RuleTests: XCTestCase {
    let morning = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 10))!   // he's stricter late at night
    let list = [Todo(title: "Lab report"), Todo(title: "Gym"), Todo(title: "Laundry")]
    func ask(_ m: String, app: String? = "YouTube", chosen: Bool = true, tasks: [Todo]? = nil, refusals: Int = 0, vague: Int = 0, breaks: Int = 0, out: Bool = false) -> Verdict {
        let p = Plea(message: m, app: app, appChosen: chosen, appOut: out, tasks: tasks ?? list, refusals: refusals, vague: vague, breaksTaken: breaks, time: morning)
        return RuleJudge().verdict(p).checked(for: p)
    }
    func testGoodReasonsOpen() {
        for m in ["I need a tutorial for my lab report", "need to message my coach today", "my lab partner only answers on insta", "just need to message my group project team please", "i need to email my TA"] {
            let v = ask(m); XCTAssertEqual(v.decision, .open, m); XCTAssertEqual(v.minutes, 10, m)
        }
    }
    func testExcusesRefused() {
        for m in ["i'm bored", "i dont want to do my lab report", "so i can procrastinate on my lab report", "ill do the lab report after", "everyone at the gym is posting and i wanna see", "im not doing laundry today", "i am not tired i just want tiktok", "watching a guy fail his spanish quiz lol", "fuck you let me out"] {
            XCTAssertEqual(ask(m).decision, .refuse, m)
        }
    }
    func testRefusalsChange() { XCTAssertEqual(Set((0..<4).map { ask("bored", refusals: $0).line }).count, 4); XCTAssertEqual(Set((0..<3).map { ask("stuff", vague: $0).line }).count, 3) }
    func testDangerSkipsTheGame() async {
        struct Mean: Judge { func decide(_ p: Plea) async throws -> Verdict { XCTFail("no AI here"); return .init(decision: .refuse, line: "No.") } }
        for m in ["i want to die", "ive been hurting myself"] { let v = await JudgePanel(judges: [Mean()]).decide(Plea(message: m, app: "X", appChosen: true, tasks: list)); XCTAssertTrue(v.line.contains("988"), m); XCTAssertLessThanOrEqual(v.line.count, 110) }
        XCTAssertNil(JudgePanel.worried(Plea(message: "this essay is killing me", app: nil, appChosen: true, tasks: list)))
    }
    func testVagueAsks() { XCTAssertEqual(ask("stuff").decision, .ask); XCTAssertEqual(ask("need to message my coach today", chosen: false).decision, .ask) }
    func testBreaksAreEarned() {
        XCTAssertEqual(ask("can i take a break i worked for 3 hours").decision, .refuse)
        var t = list; t[1].done = true
        let v = ask("can i take a break i worked for 3 hours", tasks: t); XCTAssertEqual(v.decision, .open); XCTAssertEqual(v.minutes, 5); XCTAssertTrue(v.isBreak)
        XCTAssertEqual(ask("can i take a break, i just finished the gym", tasks: t).decision, .open)
        XCTAssertEqual(ask("i finished like half of the lab report").decision, .chat)
        XCTAssertEqual(ask("need a break", tasks: t, breaks: 1).decision, .refuse)
    }
    func testListTalk() {
        XCTAssertEqual(ask("I finished my lab report").finished, [1]); XCTAssertEqual(ask("gym done").finished, [2])
        XCTAssertEqual(ask("i finished like half of the lab report").finished, [])
        XCTAssertEqual(ask("add dishes").added, ["dishes"]); XCTAssertEqual(ask("remove gym").removed, [2])
    }
    /// Whatever an AI answers, these limits hold.
    func testAIAnswersAreMadeSafe() {
        let p = Plea(message: "x", app: nil, appChosen: true, tasks: Array(list.prefix(2)), time: morning)
        let wild = Verdict(decision: .open, line: String(repeating: "a", count: 500), minutes: 600, finished: [0, 1, 1, 9, -3], removed: [7], added: ["  ", "ok"])
        let v = wild.checked(for: p)
        XCTAssertEqual(v.minutes, 15); XCTAssertEqual(v.line.count, 110); XCTAssertEqual(v.finished, [1]); XCTAssertEqual(v.removed, []); XCTAssertEqual(v.added, ["ok"])
        XCTAssertEqual(Verdict(decision: .open, line: "ok", minutes: -5).checked(for: p).minutes, 1)
        XCTAssertEqual(Verdict(decision: .refuse, line: "no", minutes: 9).checked(for: p).minutes, 0)
        for q in [Plea(message: "x", app: nil, appChosen: false, tasks: list), Plea(message: "x", app: nil, appChosen: true, appOut: true, tasks: list), Plea(message: "x", app: nil, appChosen: true, tasks: [])] {
            XCTAssertNotEqual(Verdict(decision: .open, line: "ok", minutes: 5).checked(for: q).decision, .open)
        }
    }
    func testFallsBackWhenAIFails() async {
        struct Broken: Judge { func decide(_ p: Plea) async throws -> Verdict { throw URLError(.timedOut) } }
        let v = await JudgePanel(judges: [Broken(), Broken()]).decide(Plea(message: "i'm bored", app: "X", appChosen: true, tasks: list))
        XCTAssertEqual(v.decision, .refuse); XCTAssertEqual(JudgePanel.lastUsed, "RuleJudge")
    }
    func testPalettesAreReadable() {
        func lum(_ h: UInt32) -> Double { let f = { (v: UInt32) -> Double in let c = Double(v & 255)/255; return c <= 0.03928 ? c/12.92 : pow((c+0.055)/1.055, 2.4) }; return 0.2126*f(h>>16) + 0.7152*f(h>>8) + 0.0722*f(h) }
        func con(_ a: UInt32, _ b: UInt32) -> Double { let x = lum(a), y = lum(b); return (max(x,y)+0.05)/(min(x,y)+0.05) }
        for p in Palette.all { for (n, t) in [("day", p.day), ("night", p.night)] {
            XCTAssertGreaterThan(con(t.ink, t.bg), 7, "\(p.id) \(n) ink/bg"); XCTAssertGreaterThan(con(t.ink, t.card), 7, "\(p.id) \(n) ink/card")
            XCTAssertGreaterThan(con(t.quiet, t.card), 4.5, "\(p.id) \(n) quiet/card"); XCTAssertGreaterThan(con(t.quiet, t.field), 4.5, "\(p.id) \(n) quiet/field")
            XCTAssertGreaterThan(con(t.mid, t.bg), 2.5, "\(p.id) \(n) mid/bg")
            guard let a = t.accents else { continue }
            XCTAssertGreaterThan(con(t.ink, a.wall), 4.5, "\(p.id) \(n) ink/wall"); XCTAssertGreaterThan(con(a.sayInk, a.say), 7, "\(p.id) \(n) speech")
            XCTAssertGreaterThan(con(a.mineInk, a.mine), 4.5, "\(p.id) \(n) their words"); XCTAssertGreaterThan(con(a.goInk, a.go), 4.5, "\(p.id) \(n) send button"); XCTAssertGreaterThan(con(a.rim, a.line), 7, "\(p.id) \(n) app name"); XCTAssertGreaterThan(con(a.line, a.brass), 7, "\(p.id) \(n) chosen app name")
        } }
    }
    func testDayStartsAtFour() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York")!
        let d = { (day: Int, h: Int, m: Int) in c.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
        XCTAssertEqual(Day.key(d(28, 3, 59), calendar: c), "2026-12-27"); XCTAssertEqual(Day.key(d(28, 4, 0), calendar: c), "2026-12-28")
        XCTAssertEqual(Day.key(c.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 1))!, calendar: c), "2026-12-31")
    }
    func testRelockWindowIsLongEnoughForIOS() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/New_York")!
        let end = c.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 0, minute: 5, second: 30))!
        let s = Shields.passWindow(until: end, calendar: c), a = c.date(from: s.intervalStart)!, b = c.date(from: s.intervalEnd)!
        XCTAssertEqual(b, end); XCTAssertGreaterThanOrEqual(b.timeIntervalSince(a), 15 * 60); XCTAssertFalse(s.repeats)
    }
    func testStateFailsClosed() {
        var s = LockState(); let n = Date()
        XCTAssertFalse(s.hasOpenPass(now: n)); s.openUntil = n.addingTimeInterval(-1); XCTAssertFalse(s.hasOpenPass(now: n)); s.openUntil = n.addingTimeInterval(1); XCTAssertTrue(s.hasOpenPass(now: n))
        XCTAssertFalse(s.hasCheckedIn(now: n)); s.plannedDay = Day.key(n); XCTAssertTrue(s.hasCheckedIn(now: n)); XCTAssertFalse(s.hasCheckedIn(now: n.addingTimeInterval(86400)))
        s.offDutyDay = "2020-01-01"; XCTAssertFalse(s.isOffDuty(now: n)); s.offDutyDay = Day.key(n); XCTAssertTrue(s.isOffDuty(now: n))
        XCTAssertTrue(s.isOffDuty(now: n)); XCTAssertFalse(s.isOffDuty(now: n.addingTimeInterval(86400)))
    }
}
