import XCTest

final class FlowTests: XCTestCase {
    let app = XCUIApplication()
    func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    func line(_ s: String, _ t: Double = 9) { XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch.waitForExistence(timeout: t), "never said: \(s)") }
    func say(_ s: String) { let f = app.textFields["say"]; if !f.isHittable { return XCTFail("no text box") }; f.tap(); f.typeText(s + "\n") }

    func testFlow() {
        continueAfterFailure = true
        app.launchArguments = ["-reset", "-rules"]; app.launch()
        shot("01-welcome"); app.buttons["choose"].tap()
        XCTAssertTrue(app.buttons["pick-YouTube"].waitForExistence(timeout: 15)); 
        for n in ["Instagram", "YouTube", "TikTok", "Reddit", "Snapchat", "Netflix", "Discord"] { let b = app.buttons["pick-\(n)"]; if b.exists { b.tap() } }
        sleep(1); shot("02-picker"); app.buttons["lockup"].tap(); sleep(1); shot("03-meet"); say("get an internship"); line("put off"); say("laundry"); line("remember that"); shot("03-plan")
        say("finish essay by 11:59pm, gym"); XCTAssertTrue(app.buttons["task-Gym"].waitForExistence(timeout: 9)); sleep(1); shot("04-list-typing")
        // TEST_RUNNER_COLOR=moss takes the screenshots in another theme.
        if let c = ProcessInfo.processInfo.environment["COLOR"] { app.buttons["settings"].tap(); sleep(1); app.buttons["color-\(c)"].tap(); app.buttons["close"].tap(); sleep(1) }
        app.buttons["cell-YouTube"].tap(); line("YouTube? Why?"); say("i'm bored"); line("Nope"); shot("05-no")
        if app.buttons["night"].exists { app.buttons["night"].tap(); sleep(1); shot("05-no-night"); app.buttons["night"].tap() }
        say("I need a tutorial for my essay for 10 minutes"); for i in 0..<7 { usleep(250_000); shot("06-out-\(i)") }
        line("Ten minutes"); shot("07-open"); app.buttons["skip"].tap(); usleep(500_000); shot("08-back"); line("Locked")
        app.buttons["task-Gym"].tap(); sleep(1); app.buttons["task-Finish essay"].tap(); line("What did you get done"); shot("09-prove")
        say("wrote all five pages"); line("All done"); sleep(2); shot("10-offduty")
        app.buttons["settings"].tap(); sleep(1); shot("11-settings"); app.buttons["color-lilac"].tap(); sleep(1); app.buttons["close"].tap(); sleep(1); shot("12-lilac")
        app.buttons["night"].tap(); sleep(1); shot("13-lilac-night")
    }
}
