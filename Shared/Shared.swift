import DeviceActivity
import Foundation
import ManagedSettings

/// What the app and its extensions both need to know. Lives in the app group.
/// Everything here fails closed: missing or unreadable state means "locked".
struct LockState: Codable, Equatable {
    var apps: Set<ApplicationToken> = []
    var categories: Set<ActivityCategoryToken> = []
    var sites: Set<WebDomainToken> = []

    var openApp: ApplicationToken?
    var openCategory: ActivityCategoryToken?
    var openSite: WebDomainToken?
    var openUntil: Date?
    /// Day on which everything was finished, so everything is open.
    var offDutyDay: String?
    /// Day they last told him what they have to do. Any other day means they haven't checked in yet.
    var plannedDay: String?
    /// First unfinished task, shown on the block screen.
    var nextTask: String?
    var paletteID: String?
    var night: Bool?

    func hasCheckedIn(now: Date) -> Bool { plannedDay == Day.key(now) }
    func isOffDuty(now: Date) -> Bool { offDutyDay == Day.key(now) }
    func hasOpenPass(now: Date) -> Bool { openUntil.map { $0 > now } ?? false }

    func lockedApps(now: Date) -> Set<ApplicationToken> {
        if isOffDuty(now: now) { return [] }
        guard hasOpenPass(now: now), let openApp else { return apps }
        return apps.subtracting([openApp])
    }
    func lockedCategories(now: Date) -> Set<ActivityCategoryToken> {
        if isOffDuty(now: now) { return [] }
        guard hasOpenPass(now: now), let openCategory else { return categories }
        return categories.subtracting([openCategory])
    }
    func lockedSites(now: Date) -> Set<WebDomainToken> {
        if isOffDuty(now: now) { return [] }
        guard hasOpenPass(now: now), let openSite else { return sites }
        return sites.subtracting([openSite])
    }
}

/// A day runs from 4 in the morning, so a late night still counts as the same day.
enum Day {
    static let startHour = 4
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date.addingTimeInterval(-Double(startHour) * 3600))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

enum Shared {
    static let group = "group.com.rotblock.app"
    #if DEMO
    static let defaults = UserDefaults.standard
    #else
    static let defaults = UserDefaults(suiteName: group) ?? .standard
    #endif
    static let pass = DeviceActivityName("pass")
    static let daily = DeviceActivityName("daily")
    static let firstUse = DeviceActivityEvent.Name("firstUse")

    static func load() -> LockState {
        guard let d = defaults.data(forKey: "lock"), let s = try? JSONDecoder().decode(LockState.self, from: d) else { return LockState() }
        return s
    }
    static func save(_ s: LockState) { defaults.set(try? JSONEncoder().encode(s), forKey: "lock") }

    /// What the person tapped on the block screen, so the guard can ask about it when the app opens.
    static var askedFor: Data? {
        get { defaults.data(forKey: "askedFor") }
        set { defaults.set(newValue, forKey: "askedFor") }
    }
}

enum Shields {
    /// Makes the phone match the saved state.
    static func apply(_ s: LockState, now: Date = .now) {
        let store = ManagedSettingsStore(named: .init("guard"))
        let apps = s.lockedApps(now: now), cats = s.lockedCategories(now: now), sites = s.lockedSites(now: now)
        store.shield.applications = apps.isEmpty ? nil : apps
        // An app that has a pass stays open even when its whole category is locked.
        let openApp: Set<ApplicationToken> = s.hasOpenPass(now: now) ? Set([s.openApp].compactMap { $0 }) : []
        store.shield.applicationCategories = cats.isEmpty ? nil : .specific(cats, except: openApp)
        store.shield.webDomainCategories = cats.isEmpty ? nil : .specific(cats)
        store.shield.webDomains = sites.isEmpty ? nil : sites
    }

    static func endPass() {
        var s = Shared.load()
        s.openApp = nil; s.openCategory = nil; s.openSite = nil; s.openUntil = nil
        Shared.save(s)
        apply(s)
    }

    /// Asks iOS to lock again at `end`, even if the app isn't running.
    /// iOS only accepts windows of 15 minutes or more, so the window starts in the past.
    static func passWindow(until end: Date, calendar: Calendar = .current) -> DeviceActivitySchedule {
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        return DeviceActivitySchedule(intervalStart: calendar.dateComponents(parts, from: end.addingTimeInterval(-40 * 60)),
                                      intervalEnd: calendar.dateComponents(parts, from: end), repeats: false)
    }
    static func scheduleRelock(until end: Date) throws {
        let center = DeviceActivityCenter()
        center.stopMonitoring([Shared.pass])
        try center.startMonitoring(Shared.pass, during: passWindow(until: end))
    }
    static func cancelRelock() { DeviceActivityCenter().stopMonitoring([Shared.pass]) }
    static func scheduleDailyLock() throws {
        try DeviceActivityCenter().startMonitoring(Shared.daily, during: DeviceActivitySchedule(
            intervalStart: DateComponents(hour: Day.startHour, minute: 0), intervalEnd: DateComponents(hour: Day.startHour - 1, minute: 59), repeats: true),
            // No apps named means any use of the phone, so this fires about a minute after the first pickup.
            events: [Shared.firstUse: DeviceActivityEvent(threshold: DateComponents(minute: 1), includesPastActivity: false)])
    }
}
