import Foundation
import FoundationModels

/// How long something takes. What they say wins, then common words, then the AI, then a plain guess.
enum TaskSize {
    static let unknown = 45
    static func common(_ title: String) -> Int? {
        let table: [(String, Int)] = [
            (#"thesis|dissertation|final project|capstone"#, 240),
            (#"essay|paper|project|lab report|report|presentation|slides|midterm|exam|finals?|study|application|portfolio"#, 120),
            (#"homework|hw|problem set|pset|gym|work ?out|practice|class|lecture|meeting|appointment|dentist|doctor|interview|clean"#, 60),
            (#"groceries|shopping|cook|dinner|lunch|chapter|errands?|quiz"#, 45),
            (#"laundry|vacuum|haircut"#, 30),
            (#"dishes|trash|garbage|call|text|email|reply|pay|bills?|book|rsvp|shower|water"#, 15),
        ]
        // Small jobs about big things ("email my professor about the essay") are still small.
        if title.range(of: #"^\s*(call|text|email|reply|message|pay|submit|print|send|turn in|hand in|sign up)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { return 15 }
        return table.first { title.range(of: #"\b("# + $0.0 + #")\b"#, options: [.regularExpression, .caseInsensitive]) != nil }?.1
    }
    /// "3 hours", "about 90 min", "half an hour". Also returns the text without it.
    static func said(_ s: String) -> (Int, String)? {
        let p = #"[\s(,]*\b(?:(?:that|which|it|will|should|takes?|taking|needs?|for|about|around|like|maybe|is)\s+|~\s*)*(half an?|an?|\d{1,2}(?:\.\d)?|\d{2,3}|two|three|four|five|six)\s*-?\s*(hours?|hrs?|h|minutes?|mins?)\b\)?(\s+of\b)?"#
        guard let r = try? NSRegularExpression(pattern: p, options: .caseInsensitive), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let all = Range(m.range, in: s), let a = Range(m.range(at: 1), in: s), let u = Range(m.range(at: 2), in: s) else { return nil }
        let w = s[a].lowercased(), words = ["two": 2.0, "three": 3, "four": 4, "five": 5, "six": 6]
        let n = w.hasPrefix("half") ? 0.5 : w.hasPrefix("a") ? 1 : words[w] ?? Double(w) ?? 0
        let min = Int(n * (s[u].lowercased().hasPrefix("h") ? 60 : 1)); guard min > 0, min <= 16 * 60 else { return nil }
        let rest = s.replacingCharacters(in: all, with: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return (min, rest.isEmpty ? s : rest)
    }

    @Generable enum Size { case minutes, underAnHour, coupleOfHours, mostOfADay }
    @Generable struct Answer { @Guide(description: "What the work involves, in a few words") var involves: String; var size: Size }
    /// Apple's on-device AI, for things the word list doesn't know.
    static func ai(_ title: String) async -> Int? {
        guard DeviceJudge.isAvailable else { return nil }
        let rules = """
        Say how long one to-do item usually takes one person.
        minutes: a quick chore or message, such as "return a package" or "take vitamins".
        underAnHour: an ordinary errand or short session, such as "mow the lawn" or "tutoring".
        coupleOfHours: real focused work, such as "write a cover letter and resume" or "film a video".
        mostOfADay: a huge job, such as "move apartments" or "build the whole website".
        """
        let a = try? await LanguageModelSession(instructions: rules).respond(to: "Item: \(title)", generating: Answer.self, options: GenerationOptions(samplingMode: .greedy)).content
        return a.map { switch $0.size { case .minutes: 15; case .underAnHour: 45; case .coupleOfHours: 120; case .mostOfADay: 300 } }
    }
    static func text(_ m: Int) -> String { m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : String(format: "%.1fh", Double(m) / 60) }
}

extension Todo {
    var size: Int {
        if let minutes { return minutes }
        if let at, let until, until > at { return Int(until.timeIntervalSince(at) / 60) }
        return TaskSize.common(title) ?? TaskSize.unknown
    }
    /// "by 5 PM · 2h", shown beside the task.
    var detail: String { [clock, (sizeSaid == true ? "" : "~") + TaskSize.text(size)].compactMap { $0 }.joined(separator: " · ") }
}
extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
