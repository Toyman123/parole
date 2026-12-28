@testable import GuardDemo
import XCTest

final class DayTests: XCTestCase {
    let cal = Calendar.current
    func at(_ h: Int, _ m: Int = 0, day: Int = 28) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
    func read(_ s: String, _ now: Date) -> (String, Date?, Bool?) { let t = DayReader.todo(s, now: now); return (t.title, t.at, t.isEvent) }

    func testReadsTimes() {
        let ten = at(10)
        for (s, title, when, event) in [("finish essay by 5", "finish essay", at(17), false), ("gym at 6", "gym", at(18), true), ("essay due 11:59pm", "essay", at(23, 59), false), ("dentist 2pm", "dentist", at(14), true),
                                        ("lab is due at noon", "lab", at(12), false), ("call mom at 11", "call mom", at(11), true), ("pay rent before midnight", "pay rent", at(0, day: 29), false)] as [(String, String, Date, Bool)] {
            let r = read(s, ten); XCTAssertEqual(r.0, title, s); XCTAssertEqual(r.1, when, s); XCTAssertEqual(r.2, event, s)
        }
        for s in ["read chapter 4", "essay due tomorrow at 5", "write 3 pages", "do 5 problems", "meet at 221 Baker", "finish by 2 pages", "problems 3-5"] { XCTAssertNil(read(s, ten).1, s); XCTAssertEqual(read(s, ten).0, s) }
        let c = DayReader.todo("class 2-3:30", now: ten); XCTAssertEqual(c.title, "class"); XCTAssertEqual(c.at, at(14)); XCTAssertEqual(c.until, at(15, 30))
        XCTAssertEqual(read("gym at 9", at(20)).1, at(21)); XCTAssertEqual(read("sleep by 1", at(23)).1, at(1, day: 29))
    }
    func testSplits() {
        XCTAssertEqual(DayReader.split("finish essay by 5, gym at 6 and call mom"), ["finish essay by 5", " gym at 6", "call mom"])
        XCTAssertEqual(DayReader.split("I have class and then laundry"), ["I have class", "laundry"]); XCTAssertEqual(DayReader.split("make mac and cheese").count, 1)
    }
    func testMinutesAsked() {
        for (s, n) in [("need it for 20 minutes to message my coach", 20), ("half an hour for the lab video", 30), ("an hour", 60), ("just 5 min pls", 5), ("ten minutes", 10), ("i studied for 3 hours", nil), ("need the lab video", nil)] as [(String, Int?)] { XCTAssertEqual(DayReader.minutesAsked(s), n, s) }
    }
    func ask(_ m: String, _ tasks: [Todo], _ now: Date, breaks: Int = 0, used: Int = 0) -> Verdict { let p = Plea(message: m, app: "YouTube", appChosen: true, tasks: tasks, breaksTaken: breaks, usedMinutes: used, time: now); return RuleJudge().verdict(p).checked(for: p) }
    func day(_ s: [String], _ now: Date, done: Int = 0) -> [Todo] { s.enumerated().map { var t = DayReader.todo($0.element, now: now); t.done = $0.offset < done; return t } }

    func testSetTime() {
        let d = day(["lab report", "gym"], at(10))
        XCTAssertEqual(ask("video for my lab report for 20 minutes", d, at(10)).minutes, 20); XCTAssertEqual(ask("video for my lab report for 2 minutes", d, at(10)).minutes, 2)
        XCTAssertEqual(ask("video for my lab report for 2 hours", d, at(10)).minutes, 30); XCTAssertEqual(ask("video for my lab report", d, at(10)).minutes, 10)
        XCTAssertEqual(ask("video for my lab report for 30 minutes", d, at(10), used: 60).minutes, 5)
    }
    func testHeDecidesTheTime() {
        let lots = day(["lab report", "gym", "laundry", "essay", "call mom", "groceries"], at(10)), some = Array(lots.prefix(3)), few = Array(lots.prefix(2))
        let no = ask("need to message my coach today for 20 minutes", lots, at(10)); XCTAssertEqual(no.decision, .refuse); XCTAssertEqual(no.offer, 5); XCTAssertTrue(no.line.contains("hours of work left. No."), no.line); XCTAssertLessThan(no.line.count, 110)
        XCTAssertEqual(ask("video for my lab report for 20 minutes", lots, at(10)).offer, 10); XCTAssertEqual(ask("video for my lab report for 5 minutes", lots, at(10)).minutes, 5)
        XCTAssertEqual(ask("need to message my coach today", lots, at(10)).minutes, 5)
        XCTAssertEqual(ask("video for my lab report for 20 minutes", some, at(10)).minutes, 15); XCTAssertEqual(ask("video for my lab report for 20 minutes", few, at(10)).minutes, 20)
        XCTAssertEqual(ask("need to message my coach today for 30 minutes", few, at(10)).minutes, 15)
        let night = ask("video for my lab report for 25 minutes", some, at(22)); XCTAssertEqual(night.decision, .refuse); XCTAssertTrue(night.line.contains("It’s 10 PM"), night.line)
        var one = lots; one[5].done = true; XCTAssertEqual(ask("i'm bored", one, at(10)).decision, .refuse); one[4].done = true; XCTAssertEqual(ask("i'm bored", one, at(10)).decision, .open)
    }
    func testSizeBeatsCount() {
        let tiny = day(["dishes", "take out trash", "call mom", "email prof", "pay rent", "laundry"], at(10)), huge = day(["thesis chapter 6 hours"], at(10))
        XCTAssertEqual(ask("need to message my coach today for 15 minutes", tiny, at(10)).minutes, 15)
        let no = ask("need to message my coach today for 15 minutes", huge, at(10)); XCTAssertEqual(no.decision, .refuse); XCTAssertEqual(no.offer, 5); XCTAssertTrue(no.line.contains("big one"), no.line)
        XCTAssertEqual(day(["email professor about essay"], at(10))[0].size, 15); XCTAssertEqual(day(["class 2-3:30"], at(10))[0].size, 90)
        for (s, m, title) in [("essay 3 hours", 180, "essay"), ("study for about 90 min", 90, "study"), ("read for half an hour", 30, "read"), ("essay (2h) by 5", 120, "essay"), ("2 hours of studying", 120, "studying"), ("around 3 hours of coding", 180, "coding")] { let t = DayReader.todo(s, now: at(10)); XCTAssertEqual(t.size, m, s); XCTAssertEqual(t.title, title, s) }
    }
    func testNeverRunsIntoTheNextThing() {
        let d = day(["lab report", "gym at 6"], at(10))
        XCTAssertEqual(ask("video for my lab report for 30 minutes", d, at(17, 40)).minutes, 15); XCTAssertEqual(ask("video for my lab report", d, at(17, 57)).minutes, 3); XCTAssertEqual(ask("video for my lab report", d, at(18, 10)).minutes, 5)
    }
    func testDeadlineHelpsItsOwnTask() {
        let d = day(["essay by 5", "gym"], at(10))
        XCTAssertEqual(ask("video for my essay for 20 minutes", d, at(16, 30)).minutes, 20); XCTAssertEqual(ask("video for my essay for 20 minutes", d, at(17, 30)).minutes, 20)
        let c = ask("need to message my coach today for 20 minutes", d, at(16, 30)); XCTAssertEqual(c.offer, 5); XCTAssertTrue(c.line.contains("due at 5 PM"), c.line); XCTAssertLessThan(c.line.count, 110); XCTAssertEqual(ask("need to message my coach today for 20 minutes", d, at(17, 30)).offer, 5)
    }
    func testBreaksDependOnTheDay() {
        let d = day(["laundry", "essay by 5", "dishes"], at(10), done: 1)
        XCTAssertEqual(ask("i'm bored", d, at(10)).decision, .open); XCTAssertEqual(ask("i need a break for 10 minutes", d, at(11)).minutes, 10); XCTAssertEqual(ask("i need a break for 10 minutes", d, at(15)).decision, .refuse) // two hours of essay, two hours to go
        let soon = ask("i need a break", d, at(16, 30)); XCTAssertEqual(soon.decision, .refuse); XCTAssertTrue(soon.line.contains("due in 30 minutes"), soon.line)
        let late = ask("i'm bored", d, at(18)); XCTAssertEqual(late.decision, .refuse); XCTAssertTrue(late.line.contains("was due at 5 PM"), late.line)
        XCTAssertEqual(ask("i'm bored", d, at(10), breaks: 1).decision, .refuse); XCTAssertEqual(ask("so i can procrastinate", d, at(10)).decision, .refuse)
        XCTAssertEqual(ask("i'm bored", day(["essay", "gym"], at(10)), at(10)).decision, .refuse)
    }
    func testDayOverrulesAnyAI() {
        let p = Plea(message: "x", app: "X", appChosen: true, tasks: day(["a", "gym at 6"], at(10), done: 1), time: at(17, 50))
        XCTAssertEqual(Verdict(decision: .open, line: "sure", minutes: 30, isBreak: true).checked(for: p).decision, .refuse)
        XCTAssertEqual(Verdict(decision: .open, line: "sure", minutes: 30).checked(for: p).minutes, 5)
    }
    func testBackupMessageIsTomorrow() {
        XCTAssertEqual(Checkin.backup(after: at(10)).day, 29); XCTAssertEqual(Checkin.backup(after: at(1, day: 29)).day, 29); XCTAssertEqual(Checkin.backup(after: at(10)).hour, 9)
    }
}
