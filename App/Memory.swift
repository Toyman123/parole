import Foundation

/// What he remembers about one day. Stays on the phone, unless the Claude server is set up.
struct DayRecord: Codable, Equatable, Identifiable {
    struct Opened: Codable, Equatable { var app: String?; var minutes: Int; var why: String }
    var day: String
    var done: [String] = []
    var left: [Todo] = []
    var opened: [Opened] = []
    var id: String { day }
    var minutes: Int { opened.reduce(0) { $0 + $1.minutes } }

    static let kept = 14
    /// "Sun", from "2026-12-27".
    var name: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: day) else { return day }
        f.dateFormat = "EEE, MMM d"; return f.string(from: d)
    }
    var summary: String { "\(done.count) of \(done.count + left.count) done, \(minutes) min opened" }
}

extension Todo {
    /// Third day in a row on the list, or more.
    var isStale: Bool { !done && (daysCarried ?? 0) >= 2 }
}
