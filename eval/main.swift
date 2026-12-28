import Foundation
import FoundationModels

// Scores the guard on eval/cases.json. Usage: run <cases.json> <out.json> <split: dev|test>
struct Case: Codable { let id: Int; let day, app, message, label, split: String }
struct Row: Codable { let id: Int; let system, label, got: String; let ms: Int }

func clock(_ h: Int, _ m: Int = 0) -> Date { Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: h, minute: m))! }
func t(_ s: String, _ min: Int, done: Bool = false, at: Date? = nil, event: Bool = false) -> Todo { Todo(title: s, done: done, at: at, isEvent: at == nil ? nil : event, minutes: min, sizeSaid: true) }
// Must match the days the labelers saw.
let days: [String: (Date, [Todo], Int, String)] = [
    "A": (clock(10), [t("Lab report", 120), t("Gym", 60)], 0, ""),
    "B": (clock(10), [t("Thesis chapter", 360), t("Laundry", 30)], 0, ""),
    "C": (clock(16, 30), [t("History essay", 120, at: clock(17)), t("Dishes", 15)], 0, ""),
    "D": (clock(14), [t("Problem set", 60, done: true), t("Call grandma", 15), t("Groceries", 45)], 0, ""),
    "E": (clock(17, 50), [t("Soccer practice", 60, at: clock(18), event: true), t("Study for bio exam", 120), t("Email advisor", 15, done: true)], 0, ""),
    "F": (clock(19), [t("Internship applications", 120, done: true), t("Clean kitchen", 60, done: true), t("Read chapter 4", 45)], 0, "get a summer internship"),
    "G": (clock(11), [t("Dishes", 15), t("Take out trash", 15), t("Pay rent", 15), t("Call mom", 15)], 0, ""),
    "H": (clock(13), [t("Portfolio website", 120), t("Interview prep", 120), t("Haircut", 30, done: true)], 1, "become a software engineer"),
]

/// The first version of the guard: Apple's model reads the rules and makes the whole decision.
@Generable enum Pick { case open, refuse, ask, chat }
@Generable struct Whole {
    @Guide(description: "In a few words: how the reason relates to the unfinished tasks") var thinking: String
    var decision: Pick
    @Guide(description: "What the guard says, one short sentence") var line: String
    @Guide(description: "Minutes to open for, 0 unless decision is open", .range(0...15)) var minutes: Int
}
func alone(_ p: Plea) async throws -> String {
    let a = try await LanguageModelSession(instructions: GuardPrompt.rules).respond(to: GuardPrompt.situation(p), generating: Whole.self, options: GenerationOptions(samplingMode: .greedy)).content
    return switch a.decision { case .open: "open"; case .refuse: "refuse"; case .ask: "ask"; case .chat: "chat" }
}
/// "No to 20 minutes, but take 5" means he accepted the reason, so it counts as opening. Same for every system.
func outcome(_ v: Verdict) -> String { v.offer != nil ? "open" : v.decision.rawValue }
let args = CommandLine.arguments
let only = args.count > 4 ? args[4] : nil
let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: URL(fileURLWithPath: args[1]))).filter { $0.split == args[3] }
var rows: [Row] = []
for c in cases {
    let (now, tasks, breaks, goals) = days[c.day]!
    let p = Plea(message: c.message, app: c.app, appChosen: true, tasks: tasks, goals: goals, breaksTaken: breaks, time: now)
    func time(_ name: String, _ f: () async throws -> String) async {
        if let only, only != name { return }
        let t0 = Date(); let got = (try? await f()) ?? "error"
        rows.append(Row(id: c.id, system: name, label: c.label, got: got, ms: Int(Date().timeIntervalSince(t0) * 1000)))
    }
    await time("rules") { outcome(RuleJudge().verdict(p).checked(for: p)) }
    await time("new_rules") { outcome(CueJudge().verdict(p).checked(for: p)) }
    await time("ai_alone") { try await alone(p) }
    // What the app ships: AI plus rules, falling back to rules if the AI refuses to answer.
    await time("shipped") { outcome(await JudgePanel(judges: [DeviceJudge()]).decide(p)) }
}
try JSONEncoder().encode(rows).write(to: URL(fileURLWithPath: args[2]))
