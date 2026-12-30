@testable import GuardDemo
import XCTest

@MainActor final class WardenTests: XCTestCase {
    struct Scripted: Judge { let v: Verdict; var wait = 0.0; func decide(_ p: Plea) async throws -> Verdict { if wait > 0 { try await Task.sleep(for: .seconds(wait)) }; return v } }
    var clock = Date(timeIntervalSince1970: 1_798_480_000)
    let suite = "guard-tests"

    func make(_ j: Judge = RuleJudge(), n: Int = 5, fresh: Bool = true, met: Bool = true) -> Warden {
        let d = UserDefaults(suiteName: suite)!; if fresh { d.removePersistentDomain(forName: suite) }
        let w = Warden(judge: j, store: d); w.stage.still = true; w.now = { self.clock }
        w.stage.resize(CGSize(width: 390, height: 600), smallest: 500, scale: 3, count: n)
        w.start()
        if fresh { w.met = met; w.setApps((0..<n).map { GuardedApp(id: "a\($0)", name: "App\($0)", kind: .demo(icon: URL(string: "https://example.com")!)) }) }
        return w
    }
    func idle(_ w: Warden, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<400 { if !w.busy { return }; try? await Task.sleep(for: .milliseconds(10)) }
        XCTFail("still busy", file: file, line: line)
    }
    func say(_ w: Warden, _ s: String) async { w.send(s); await idle(w) }

    func testWholeDay() async {
        let w = make(); XCTAssertEqual(w.step, .plan)
        w.tap("a0"); XCTAssertTrue(w.line.hasPrefix("First")); await say(w, "nothing"); XCTAssertEqual(w.step, .plan)
        await say(w, "finish essay, i need to gym"); XCTAssertEqual(w.tasks.map(\.title), ["Finish essay", "Gym"])
        w.tap("a1"); XCTAssertEqual(w.line, "App1? Why?"); await say(w, "i'm bored"); XCTAssertNil(w.openID)
        await say(w, "I need a tutorial for my essay")
        XCTAssertEqual(w.openID, "a1"); XCTAssertEqual(w.end, clock.addingTimeInterval(600)); XCTAssertEqual(w.line, "Ten minutes. Make it count."); XCTAssertTrue(w.stage.cells["a1"]!.out)
        w.tap("a2"); XCTAssertEqual(w.line, "One at a time.")
        clock += 599; w.tick(); XCTAssertEqual(w.step, .open); clock += 1; w.tick(); XCTAssertNil(w.openID); await idle(w)
        XCTAssertTrue(w.stage.cells["a1"]!.locked); XCTAssertEqual(w.stage.cells["a1"]!.bar, 0); XCTAssertEqual(w.line, "Locked. “Finish essay” next?")
    }
    func testLastTickNeedsAnAnswer() async {
        let w = make(); await say(w, "essay, gym")
        w.toggle(w.tasks[0].id); XCTAssertTrue(w.tasks[0].done)
        w.toggle(w.tasks[1].id); XCTAssertFalse(w.tasks[1].done); XCTAssertFalse(w.offDuty)
        await say(w, "yes"); XCTAssertFalse(w.offDuty); await say(w, "ran three miles and lifted"); XCTAssertTrue(w.offDuty)
        w.tap("a3"); await idle(w); XCTAssertEqual(w.openID, "a3"); XCTAssertNil(w.end)
        w.toggle(w.tasks[0].id); XCTAssertFalse(w.offDuty); XCTAssertEqual(w.end, clock.addingTimeInterval(600)); XCTAssertTrue(w.line.hasPrefix("Back to work"))
        try? await Task.sleep(for: .milliseconds(600)); XCTAssertTrue(w.stage.cells.filter { $0.key != "a3" }.allSatisfy { $0.value.bar == 0 && $0.value.locked })
    }
    func testCantDeleteYourWayOut() async {
        let w = make(); await say(w, "essay"); w.remove(w.tasks[0].id); XCTAssertEqual(w.tasks.count, 1)
        await say(w, "add gym"); w.toggle(w.tasks[1].id); w.remove(w.tasks[0].id); XCTAssertEqual(w.tasks.count, 2); XCTAssertFalse(w.offDuty)
        w.remove(w.tasks[1].id); XCTAssertEqual(w.tasks.count, 1); w.undo(); XCTAssertEqual(w.tasks.map(\.title), ["Essay", "Gym"])
    }
    func testAICantRemoveOnlyTask() async {
        let w = make(Scripted(v: .init(decision: .chat, line: "ok", removed: [1]))); await say(w, "essay"); await say(w, "remove it"); XCTAssertEqual(w.tasks.count, 1); XCTAssertFalse(w.offDuty)
    }
    func testNewDayDuringRelease() async {
        let w = make(); w.stage.still = false; await say(w, "essay, gym"); w.tap("a0"); w.send("need a video for my essay"); try? await Task.sleep(for: .seconds(1.9)); w.newDay(); try? await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(w.step, .plan); XCTAssertNil(w.openID); XCTAssertNil(w.stage.walker); XCTAssertFalse(w.stage.keyFlying); XCTAssertFalse(w.busy); XCTAssertTrue(w.stage.cells.values.allSatisfy { $0.locked && $0.bar == 0 && !$0.out })
    }
    func testListChangedWhileThinking() async {
        let w = make(Scripted(v: .init(decision: .open, line: "ok", minutes: 5), wait: 0.2)); await say(w, "essay, gym"); w.tap("a0"); w.send("x"); w.toggle(w.tasks[0].id); await idle(w); XCTAssertNil(w.openID); XCTAssertTrue(w.line.hasPrefix("Hang on"))
    }
    func testQueuedWordsArentLost() async {
        let w = make(Scripted(v: .init(decision: .refuse, line: "no"), wait: 0.1)); await say(w, "essay, gym"); w.tap("a0"); w.send("bored"); w.startAdding(); w.send("laundry"); await idle(w); try? await Task.sleep(for: .milliseconds(50)); XCTAssertEqual(w.tasks.last?.title, "Laundry")
    }
    func testRelaunch() async {
        let w = make(); await say(w, "essay, gym"); w.tap("a1"); await say(w, "need a video for my essay"); w.paletteID = "sky"; w.goals = "internship"
        let b = make(fresh: false); XCTAssertEqual(b.openID, "a1"); XCTAssertEqual(b.end, w.end); XCTAssertEqual(b.paletteID, "sky"); XCTAssertEqual(b.goals, "internship"); XCTAssertEqual(b.apps.count, 5)
        clock += 3600; let c = make(fresh: false); XCTAssertNil(c.openID); XCTAssertEqual(c.step, .idle); XCTAssertEqual(c.tasks.count, 2)
        clock += 86400; let d = make(fresh: false); XCTAssertEqual(d.step, .plan); XCTAssertTrue(d.tasks.isEmpty); XCTAssertEqual(d.apps.count, 5)
    }
    func testCheckInWithTimes() async {
        let w = make(); let hour = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: clock)!; clock = hour; w.newDay()
        await say(w, "essay by 5 and gym at 6"); XCTAssertEqual(w.tasks.map(\.title), ["Essay", "Gym"]); XCTAssertEqual(w.tasks.map(\.clock), ["by 5 PM", "6 PM"]); XCTAssertEqual(w.line, "Got it. I’ll watch the clock.")
        w.tap("a0"); await say(w, "need a video for my essay for 25 minutes"); XCTAssertEqual(w.end, clock.addingTimeInterval(25 * 60)); w.lockUp(); await idle(w)
        clock = hour.addingTimeInterval(7.5 * 3600 + 600); w.tap("a0"); await say(w, "need to message my coach about it for 30 minutes"); XCTAssertNil(w.openID); XCTAssertTrue(w.line.contains("is late. No. Five"), w.line)
        await say(w, "ok fine"); XCTAssertEqual(w.openID, "a0"); XCTAssertEqual(w.end, clock.addingTimeInterval(5 * 60))
    }
    func testSizes() async {
        let w = make(); w.sizer = { $0 == "Zorb" ? 300 : nil }; clock = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: clock)!; w.newDay()
        await say(w, "zorb, gym"); try? await Task.sleep(for: .milliseconds(50)); XCTAssertEqual(w.tasks.map(\.size), [300, 60]); XCTAssertEqual(w.tasks[0].detail, "~5h")
        await say(w, "zorb takes 20 minutes"); XCTAssertEqual(w.tasks[0].size, 20); XCTAssertEqual(w.tasks[0].detail, "20m"); XCTAssertEqual(w.tasks.count, 2)
        w.newDay(); await say(w, "no"); await say(w, "essay 5 hours by 9pm, study"); XCTAssertEqual(w.line, "About seven hours of work. Full day."); XCTAssertEqual(w.tasks[0].title, "Essay"); XCTAssertEqual(w.tasks[0].detail, "by 9 PM · 5h")
    }
    func testAsksForTimes() async {
        let w = make(); clock = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: clock)!; w.newDay()
        await say(w, "essay, gym"); XCTAssertTrue(w.line.hasSuffix("anything huge?")); await say(w, "gym is at 6"); XCTAssertEqual(w.tasks[1].clock, "6 PM"); XCTAssertEqual(w.tasks.count, 2)
        w.newDay(); await say(w, "no"); await say(w, "essay, gym"); await say(w, "nope"); XCTAssertTrue(w.line.hasPrefix("Okay"))
    }
    func testMeetsYouFirst() async {
        let w = make(met: false); XCTAssertTrue(w.line.contains("working toward")); w.tap("a0"); XCTAssertTrue(w.line.contains("working toward"))
        await say(w, "get an internship"); XCTAssertEqual(w.goals, "get an internship"); XCTAssertTrue(w.line.contains("put off")); await say(w, "laundry"); XCTAssertEqual(w.avoids, "laundry"); XCTAssertTrue(w.met); XCTAssertTrue(w.tasks.isEmpty)
        await say(w, "gym, laundry"); XCTAssertEqual(w.tasks.count, 2); w.tap("a0"); await say(w, "i'm bored"); XCTAssertTrue(w.line.contains("Laundry"), w.line)
        w.newDay(); XCTAssertNil(w.intro)
    }
    func testRemembersYesterday() async {
        let w = make(); clock = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: clock)!; w.newDay()
        await say(w, "essay by 5, gym"); w.toggle(w.tasks[1].id); w.tap("a0"); await say(w, "need a video for my essay"); clock += 300; w.lockUp(); await idle(w)
        clock += 86400; let b = make(fresh: false); XCTAssertEqual(b.step, .plan); XCTAssertTrue(b.line.contains("didn’t finish “Essay”"), b.line)
        XCTAssertEqual(b.history.last?.done, ["Gym"]); XCTAssertEqual(b.history.last?.minutes, 5); XCTAssertEqual(b.history.last?.opened.first?.app, "App0")
        await say(b, "yes and laundry"); XCTAssertEqual(b.tasks.map(\.title), ["Essay", "Laundry"]); XCTAssertNil(b.tasks[0].at); XCTAssertEqual(b.tasks[0].daysCarried, 1); XCTAssertNil(b.tasks[1].daysCarried)
        clock += 86400; b.wokeUp(); await say(b, "finish the essay by 6, dishes"); XCTAssertEqual(b.tasks.map(\.title), ["Essay", "Laundry", "Dishes"]); XCTAssertEqual(b.tasks[0].daysCarried, 2); XCTAssertEqual(b.tasks[0].clock, "by 6 PM")
        b.toggle(b.tasks[2].id); b.tap("a0"); await say(b, "can i take a break"); XCTAssertNil(b.openID); XCTAssertTrue(b.line.contains("three days"), b.line)
        clock += 86400; b.wokeUp(); await say(b, "no"); XCTAssertEqual(b.step, .plan); await say(b, "read"); XCTAssertEqual(b.tasks.map(\.title), ["Read"]); XCTAssertEqual(b.history.count, 3)
        b.forget(); XCTAssertTrue(b.history.isEmpty); XCTAssertFalse(b.met)
    }
    func testNewDayButtonKeepsUnfinished() async {
        let w = make(); await say(w, "essay, gym"); w.newDay(); XCTAssertTrue(w.line.contains("Essay")); await say(w, "yep"); XCTAssertEqual(w.tasks.count, 2); XCTAssertNil(w.tasks[0].daysCarried)
    }
    func testManyApps() async {
        let w = make(n: 12); await say(w, "essay, gym"); XCTAssertEqual(w.stage.cells.count, 12); w.tap("a11"); await say(w, "need a video for my essay"); XCTAssertEqual(w.openID, "a11")
        w.setApps(Array(w.apps.prefix(3))); XCTAssertNil(w.openID); XCTAssertEqual(w.stage.cells.count, 3); XCTAssertEqual(w.step, .idle)
    }
    func testOldGreenMovesToBrickOnce() throws {
        let d = UserDefaults(suiteName: "palette-test")!; d.removePersistentDomain(forName: "palette-test")
        func load() -> Warden { let w = Warden(store: d); w.start(); return w }
        func save(_ p: String) throws { d.set(try JSONEncoder().encode(Warden.Saved(palette: p)), forKey: "warden") }
        try save("moss"); XCTAssertEqual(load().paletteID, "brick")
        try save("sky"); XCTAssertEqual(load().paletteID, "sky")
        let w = load(); w.paletteID = "moss"; XCTAssertEqual(load().paletteID, "moss", "green picked on purpose stays")
    }
}
