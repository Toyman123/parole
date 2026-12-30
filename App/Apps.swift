import FamilyControls
import ManagedSettings
import SwiftUI

/// Anything the guard can lock: an app, a whole category, a website, or a stand-in for the demo.
struct GuardedApp: Codable, Identifiable, Equatable {
    enum Kind: Codable, Equatable { case app(ApplicationToken), category(ActivityCategoryToken), site(WebDomainToken), demo(icon: URL) }
    let id: String
    var name: String?
    let kind: Kind

    /// Does this match what the block screen saved when someone tapped "Talk to the guard"?
    func matches(_ asked: Data) -> Bool {
        let d = JSONDecoder()
        switch kind {
        case .app(let t): return (try? d.decode(ApplicationToken.self, from: asked)) == t
        case .category(let t): return (try? d.decode(ActivityCategoryToken.self, from: asked)) == t
        case .site(let t): return (try? d.decode(WebDomainToken.self, from: asked)) == t
        case .demo: return false
        }
    }
}

extension FamilyActivitySelection {
    init(_ apps: [GuardedApp]) {
        self.init()
        for a in apps { switch a.kind {
            case .app(let t): applicationTokens.insert(t)
            case .category(let t): categoryTokens.insert(t)
            case .site(let t): webDomainTokens.insert(t)
            case .demo: break } }
    }
    /// Keeps the order of apps already there; new ones go at the end.
    func merged(into old: [GuardedApp], names: [ApplicationToken: String]) -> [GuardedApp] {
        var out = old.filter { a in switch a.kind {
            case .app(let t): applicationTokens.contains(t)
            case .category(let t): categoryTokens.contains(t)
            case .site(let t): webDomainTokens.contains(t)
            case .demo: false } }
        func has(_ k: GuardedApp.Kind) -> Bool { out.contains { $0.kind == k } }
        for t in applicationTokens where !has(.app(t)) { out.append(.init(id: UUID().uuidString, name: names[t], kind: .app(t))) }
        for t in categoryTokens where !has(.category(t)) { out.append(.init(id: UUID().uuidString, name: nil, kind: .category(t))) }
        for t in webDomainTokens where !has(.site(t)) { out.append(.init(id: UUID().uuidString, name: nil, kind: .site(t))) }
        return out
    }
}

/// The real icon, drawn by iOS for real picks. Our app never sees the picture itself.
struct AppIcon: View {
    let app: GuardedApp, side: CGFloat
    var square = false
    var body: some View {
        Group {
            switch app.kind {
            case .app(let t): Label(t).labelStyle(.iconOnly).scaleEffect(side / 30)
            case .category(let t): Label(t).labelStyle(.iconOnly).scaleEffect(side / 30)
            case .site(let t): Label(t).labelStyle(.iconOnly).scaleEffect(side / 30)
            case .demo(let u): DemoIcon(url: u)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: square ? 0 : side * 0.23, style: .continuous))
        .accessibilityHidden(true)
    }
}
struct AppName: View {
    let app: GuardedApp
    var body: some View {
        switch app.kind {
        case .app(let t): Label(t).labelStyle(.titleOnly)
        case .category(let t): Label(t).labelStyle(.titleOnly)
        case .site(let t): Label(t).labelStyle(.titleOnly)
        case .demo: Text(app.name ?? "")
        }
    }
}

@MainActor final class IconCache {
    static let shared = IconCache()
    private var images: [URL: UIImage] = [:]
    private func file(_ u: URL) -> URL { URL.cachesDirectory.appending(path: "icon-" + u.absoluteString.unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) }.description) }
    func ready(_ u: URL) -> UIImage? {
        if let i = images[u] { return i }
        if let i = UIImage(contentsOfFile: file(u).path) { images[u] = i; return i }
        return nil
    }
    func load(_ u: URL) async -> UIImage? {
        if let i = ready(u) { return i }
        guard let (d, _) = try? await URLSession.shared.data(from: u), let i = UIImage(data: d) else { return nil }
        images[u] = i; try? d.write(to: file(u)); return i
    }
}
struct DemoIcon: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Color.gray.opacity(0.35)
            if let i = image ?? IconCache.shared.ready(url) { Image(uiImage: i).resizable() }
        }
        .task(id: url) { image = await IconCache.shared.load(url) }
    }
}

/// Turns the guard's decisions into real Screen Time locks. Does nothing in the demo.
@MainActor enum Blocker {
    static func update(apps: [GuardedApp], open: GuardedApp?, until: Date?, offDuty: Bool, day: String, planned: Bool, next: String?, palette: String, night: Bool) {
        #if !DEMO
        let old = Shared.load()
        var s = LockState()
        for a in apps { switch a.kind {
            case .app(let t): s.apps.insert(t)
            case .category(let t): s.categories.insert(t)
            case .site(let t): s.sites.insert(t)
            case .demo: break } }
        if let open, let until { switch open.kind {
            case .app(let t): s.openApp = t
            case .category(let t): s.openCategory = t
            case .site(let t): s.openSite = t
            case .demo: break }
            s.openUntil = until }
        s.plannedDay = planned ? day : nil
        s.offDutyDay = offDuty ? day : nil
        s.nextTask = next.map { short($0, 40) }; s.paletteID = palette; s.night = night
        // Line up the relock before opening anything. If iOS refuses, keep it locked.
        if let until, s.openUntil != nil, until != old.openUntil {
            do { try Shields.scheduleRelock(until: until) } catch { s.openApp = nil; s.openCategory = nil; s.openSite = nil; s.openUntil = nil }
        } else if s.openUntil == nil, old.openUntil != nil { Shields.cancelRelock() }
        Shared.save(s)
        Shields.apply(s)
        #endif
    }

    /// Asks for Screen Time access. Returns a message when it didn't work.
    static func authorize() async -> String? {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            #if !DEMO
            try? Shields.scheduleDailyLock()
            await Checkin.allow()
            #endif
            return nil
        } catch FamilyControlsError.authorizationCanceled { return "Without Screen Time access I can’t lock anything." }
        catch FamilyControlsError.networkError { return "Screen Time needs the internet for this step. Try again." }
        catch FamilyControlsError.invalidAccountType { return "Sign in to iCloud in Settings, then try again." }
        catch { return "Screen Time said no: \(error.localizedDescription)" }
    }
    /// iOS only shares app names with some apps. Without them the guard says "this one".
    static func names() async -> [ApplicationToken: String] {
        if #available(iOS 26.4, *), AuthorizationCenter.shared.authorizationStatus == .approvedWithDataAccess,
           let all = try? await FamilyActivityData.shared.installedApplications {
            return Dictionary(all.compactMap { a in a.token.flatMap { t in a.localizedDisplayName.map { (t, $0) } } }, uniquingKeysWith: { a, _ in a })
        }
        return [:]
    }
}

/// App Store search, so the demo can use any app's real name and icon.
struct StoreApp: Decodable, Identifiable, Equatable {
    let trackId: Int, trackName: String, artworkUrl512: URL
    var id: Int { trackId }
    /// "TikTok - Videos, Shop & LIVE" becomes "TikTok".
    var shortName: String {
        let cut = trackName.split(whereSeparator: { ":-–—|,•(".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? trackName
        return cut.isEmpty ? trackName : cut
    }
    var guarded: GuardedApp { .init(id: "store-\(trackId)", name: shortName, kind: .demo(icon: artworkUrl512)) }

    private struct Page: Decodable { let results: [StoreApp] }
    private static func get(_ path: String, _ q: [URLQueryItem]) async throws -> [StoreApp] {
        var c = URLComponents(string: "https://itunes.apple.com/\(path)")!; c.queryItems = q
        return try JSONDecoder().decode(Page.self, from: try await URLSession.shared.data(from: c.url!).0).results
    }
    static func search(_ s: String) async throws -> [StoreApp] {
        try await get("search", [.init(name: "term", value: s), .init(name: "entity", value: "software"), .init(name: "country", value: "us"), .init(name: "limit", value: "20")])
    }
    /// Instagram, YouTube, TikTok, Reddit, X, Snapchat, Netflix, Discord, Facebook, Twitch
    static let popular = [389801252, 544007664, 835599320, 1064216828, 333903271, 447188370, 363590051, 985746746, 284882215, 460177396]
    static func suggestions() async throws -> [StoreApp] {
        let r = try await get("lookup", [.init(name: "id", value: popular.map(String.init).joined(separator: ",")), .init(name: "country", value: "us")])
        return popular.compactMap { id in r.first { $0.trackId == id } }
    }
}
