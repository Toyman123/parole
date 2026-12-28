import SwiftUI
import UserNotifications

@main
struct GuardApp: App {
    @State private var w: Warden
    @Environment(\.scenePhase) private var phase

    init() {
        let args = ProcessInfo.processInfo.arguments
        #if DEMO
        if args.contains("-reset") { Shared.defaults.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "") }
        let judge: Judge = args.contains("-rules") ? RuleJudge() : JudgePanel.standard()
        #else
        let judge: Judge = JudgePanel.standard()
        #endif
        let w = Warden(judge: judge)
        if !args.contains("-rules") { w.sizer = TaskSize.ai }
        _w = State(initialValue: w)
    }
    var body: some Scene {
        WindowGroup {
            HomeView(w: w)
                .task { w.start(); w.wokeUp() }
                .onChange(of: phase) { _, p in if p == .active { w.wokeUp() } }
        }
    }
}
