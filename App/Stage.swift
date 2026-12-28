import SwiftUI

/// The room: positions, moods and movement, measured in art pixels. Knows nothing about rules or tasks.
@MainActor @Observable
final class Stage {
    enum Mood { case flat, yes, no, ask, think }
    struct Cell { var bar = 0.0; var locked = true; var out = false; var shake = Date.distantPast }

    // Layout
    var W = 130
    var H = 200
    var S: CGFloat = 3
    var CH = 51
    var CW = 24
    var mini = false
    var clockY = 0
    var scroll: CGFloat = 0
    var count = 5
    var FL: Int { H - 8 }

    // Guard
    var gx = 65.0
    var hop = 0.0
    var dir = 1
    var walking = false
    var fast = false
    var sitting = false
    var reach = false
    var hasKey = true
    var mood = Mood.flat
    var shakeUntil = Date.distantPast
    var look = 0.0
    // Key in the air, door, and the app that's out of its cell
    var keyFlying = false
    var kx = 0.0
    var ky = 0.0
    var doorOpen = false
    var walker: String?
    var ax = 0.0
    var ay = 0.0
    var stepping = false
    var cells: [String: Cell] = [:]

    var still = false

    func resize(_ size: CGSize, smallest: CGFloat, scale: CGFloat, count n: Int) {
        guard size.width > 0, size.height > 0 else { return }
        S = max(1, (size.width * scale / 130).rounded()) / scale
        W = Int((size.width / S).rounded(.up)); H = Int((size.height / S).rounded(.up)); count = n
        // More than five apps: cut one off at the edge so it's clear the row scrolls.
        CW = (n > 5 ? Int(Double(W) / 4.6) : (W - 8) / 5) & ~1
        let hm = Int((smallest / S).rounded())
        mini = hm < 120
        CH = mini ? 26 : max(40, min(58, hm - 102))
        clockY = hm - 70 >= CH + 31 ? CH + 23 : 0
        if !walking { gx = min(Double(W - 40), max(45, gx)) }
        if stepping { ay = Double(FL) }
    }
    var cellStart: Int { count > 5 ? 4 : max(3, (W - (count * (CW + 1) - 1)) / 2) }
    func cellCenter(_ i: Int) -> Double { Double(cellStart + i * (CW + 1) + CW / 2) - Double(scroll / S) }

    // MARK: Movement

    func pause(_ ms: Double) async throws { try await Task.sleep(for: .milliseconds(still ? min(ms, 30) : ms)); try Task.checkCancellation() }

    func tween(_ key: ReferenceWritableKeyPath<Stage, Double>, to end: Double, ms: Double, arc: Double = 0) async throws {
        let a = self[keyPath: key], t0 = Date()
        while true {
            try Task.checkCancellation()
            let p = still ? 1 : min(1, Date().timeIntervalSince(t0) * 1000 / ms)
            self[keyPath: key] = a + (end - a) * p - arc * 4 * p * (1 - p)
            if p >= 1 { return }
            try await Task.sleep(for: .milliseconds(12))
        }
    }
    /// Moves something across and up or down at once, with an arc.
    func fly(_ x: ReferenceWritableKeyPath<Stage, Double>, to ex: Double, _ y: ReferenceWritableKeyPath<Stage, Double>, to ey: Double, ms: Double, arc: Double = 0) async throws {
        let ax = self[keyPath: x], ay = self[keyPath: y], t0 = Date()
        while true {
            try Task.checkCancellation()
            let p = still ? 1 : min(1, Date().timeIntervalSince(t0) * 1000 / ms)
            self[keyPath: x] = ax + (ex - ax) * p
            self[keyPath: y] = ay + (ey - ay) * p - arc * 4 * p * (1 - p)
            if p >= 1 { return }
            try await Task.sleep(for: .milliseconds(12))
        }
    }
    func walk(to x: Double, speed: Double = 95) async throws {
        guard abs(x - gx) >= 1 else { return }
        dir = x < gx ? -1 : 1; walking = true; fast = speed > 30
        defer { walking = false }
        try await tween(\.gx, to: x, ms: abs(x - gx) / speed * 1000)
    }
    func bars(_ id: String, to end: Double, ms: Double) async throws {
        let a = cells[id]?.bar ?? 0, t0 = Date()
        while true {
            try Task.checkCancellation()
            let p = still ? 1 : min(1, Date().timeIntervalSince(t0) * 1000 / ms)
            cells[id, default: Cell()].bar = a + (end - a) * p
            if p >= 1 { return }
            try await Task.sleep(for: .milliseconds(12))
        }
    }
    func cheer() async throws { guard !still, !sitting, !walking else { return }; try await tween(\.hop, to: 5, ms: 110); try await tween(\.hop, to: 0, ms: 110) }
    func rattle(_ id: String, _ s: Double) { cells[id, default: Cell()].shake = Date().addingTimeInterval(s) }

    /// Where an app lands beside the guard, never on top of him or the door.
    private func landing(_ i: Int) -> Double { let c = cellCenter(i); return min(Double(W - 32), c > gx + 24 ? c : gx + 30) }

    /// Key up to the lock, bars lift, app hops down and leaves.
    func release(_ id: String, index i: Int, reading ms: Double, free: Bool, hush: () -> Void) async throws {
        if !free {
            let t0 = Date()
            try await walk(to: max(45, min(Double(W - 62), cellCenter(i) - 20)))
            dir = 1
            try await pause(max(0, ms - Date().timeIntervalSince(t0) * 1000))
            hush()
            reach = true; try await pause(90)
            hasKey = false; keyFlying = true; kx = gx + 25; ky = Double(FL - 28)
            try await fly(\.kx, to: cellCenter(i), \.ky, to: mini ? 10 : 14, ms: 340, arc: 14)
            rattle(id, 0.13); try await pause(130)
            cells[id, default: Cell()].locked = false
            async let lift: Void = bars(id, to: 1, ms: 240)
            try await fly(\.kx, to: gx + 25, \.ky, to: Double(FL - 28), ms: 330); try await lift
            keyFlying = false; hasKey = true; reach = false
        } else { hush(); try await bars(id, to: 1, ms: 120) }
        ax = cellCenter(i); ay = Double(CH - 3); walker = id; cells[id, default: Cell()].out = true
        try await fly(\.ax, to: landing(i), \.ay, to: Double(FL), ms: 380, arc: 10)
        stepping = true; doorOpen = true
        try await tween(\.ax, to: Double(W - 11), ms: max(260, (Double(W - 11) - ax) * 8))
        walker = nil; stepping = false; try await pause(90); doorOpen = false
    }

    /// Back through the door and into the cell.
    func bringBack(_ id: String, index i: Int, lock: () -> Bool, hush: () -> Void) async throws {
        doorOpen = true; walker = id; ax = Double(W - 11); ay = Double(FL); stepping = true
        let sp = landing(i)
        try await tween(\.ax, to: sp, ms: max(260, (Double(W - 11) - sp) * 9))
        doorOpen = false; stepping = false; hush()
        try await fly(\.ax, to: cellCenter(i), \.ay, to: Double(CH - 3), ms: 380, arc: 10)
        walker = nil; cells[id, default: Cell()].out = false
        if lock() { try await bars(id, to: 0, ms: 220); cells[id]?.locked = true; rattle(id, 0.2) }
    }

    func clear() {
        gx = Double(W) / 2; hop = 0; dir = 1; walking = false; sitting = false; reach = false; hasKey = true; mood = .flat
        keyFlying = false; doorOpen = false; walker = nil; stepping = false; cells = [:]
    }
    /// After a stopped animation: nothing left in mid-air.
    func settle(open: String?) {
        keyFlying = false; hasKey = true; reach = false; walker = nil; stepping = false; doorOpen = false; hop = 0; walking = false
        for k in cells.keys { cells[k]?.out = k == open }
    }
}

/// Draws rectangles on the art-pixel grid.
struct Pen {
    let c: GraphicsContext, s: CGFloat, t: Tones
    func callAsFunction(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ tone: Tone) {
        guard w > 0, h > 0 else { return }
        c.fill(Path(CGRect(x: x.rounded() * s, y: y.rounded() * s, width: w * s, height: h * s)), with: .color(t[tone]), style: FillStyle(antialiased: false))
    }
    func key(_ x0: Double, _ y0: Double, flat: Bool = false) {
        let x = x0.rounded(), y = y0.rounded(), r = self
        if flat { r(x-6, y-3, 6, 6, .ink); r(x-4, y-1, 2, 2, .bg); r(x, y-1, 8, 2, .ink); r(x+4, y+1, 2, 2, .ink); r(x+7, y+1, 1, 2, .ink) }
        else { r(x-3, y-6, 6, 6, .ink); r(x-1, y-4, 2, 2, .bg); r(x-1, y, 2, 8, .ink); r(x+1, y+4, 2, 1, .ink); r(x+1, y+6, 2, 2, .ink) }
    }
}

extension Stage {
    func drawRoom(_ r: Pen, _ t: Double, night: Bool, now: Date) {
        let W = Double(W), FL = Double(FL), top = Double(CH + 13), room = FL - top
        for (x, y) in [(0.05, 0.14), (0.80, 0.10), (0.90, 0.34), (0.03, 0.60), (0.74, 0.52)] where room > 70 {
            r(x*W, top + y*(room-44), 8, 1, .soft); r(x*W+4, top + y*(room-44)+3, 8, 1, .soft)
        }
        if clockY > 0 {
            let c = (W/2).rounded(), y = Double(clockY), n = Calendar.current.dateComponents([.hour, .minute], from: now)
            let mi = Double(n.minute ?? 0)/60 * 2 * .pi, h = (Double((n.hour ?? 0) % 12) + Double(n.minute ?? 0)/60)/12 * 2 * .pi
            r(c-6, y-8, 13, 17, .ink); r(c-8, y-6, 17, 13, .ink); r(c-5, y-6, 11, 13, .bg); r(c-6, y-5, 13, 11, .bg)
            for (a, b) in [(0.0, -5.0), (0, 5), (-5, 0), (5, 0)] { r(c+a, y+b, 1, 1, .mid) }
            for k in 0..<6 { r(c + sin(mi)*Double(k), y - cos(mi)*Double(k), 1, 1, .mid) }
            for k in 0..<4 { r(c + sin(h)*Double(k), y - cos(h)*Double(k), 2, 2, .ink) }
        }
        let dx = W - 22
        r(dx, FL-42, 20, 42, .ink)
        if doorOpen { r(dx+3, FL-39, 14, 39, night ? .bg : .ink); r(dx+3, FL-39, 4, 39, .mid); r(dx+4, FL-20, 2, 2, .bg) }
        else { r(dx+3, FL-39, 14, 39, .mid); r(dx+5, FL-35, 10, 8, .ink); r(dx+6, FL-34, 8, 6, .soft); r(dx+13, FL-19, 2, 3, .ink) }
        r(3, FL-15, 19, 3, .ink); r(5, FL-12, 2, 12, .ink); r(18, FL-12, 2, 12, .ink)
        r(7, FL-21, 6, 6, .ink); r(13, FL-20, 2, 1, .ink); r(14, FL-19, 1, 2, .ink); r(13, FL-17, 2, 1, .ink)
        let s = still ? 0 : Double(Int(t*2) % 2); r(8+s, FL-25, 1, 2, .mid); r(11-s, FL-27, 1, 2, .mid)
        r(0, FL, W, 2, .ink)
        for i in 0...Int(W/14) { r(Double(i*14 + (i%2)*3), FL+4+Double((i%2)*2), 6, 1, .mid) }
        if sitting {
            let hy = FL-41
            r(11, hy-2, 2, 3, .mid); r(4, hy, 16, 8, .ink); r(6, hy+1, 12, 4, .mid); r(10, hy+1, 3, 3, .bg); r(2, hy+7, 20, 2, .ink); r(26, hy-2, 3, 2, .mid); r.key(28, hy+6)
        }
        drawGuard(r, t, now)
    }

    private func drawGuard(_ r: Pen, _ t: Double, _ now: Date) {
        let FL = Double(FL), st = sitting, w = walking, m = mood, d = Double(dir)
        let f = w && !still ? Double(Int(t * (fast ? 11 : 7)) % 2) : 0
        let shake = m == .no && now < shakeUntil && !still ? (Int(t*14) % 2 == 0 ? -1.0 : 1.0) : 0
        let B = st && !still && sin(t*2) > 0.2 ? 1.0 : 0
        let X = gx.rounded() - 17 + shake, Y = FL - 42 - hop.rounded() - f - (st ? 4 : 0)
        if st { r(X-1, FL-9, 36, 3, .mid); r(X+1, FL-6, 3, 6, .mid); r(X+30, FL-6, 3, 6, .mid) }
        r(X+2, Y+10+B, 30, 27-B, .ink); r(X, Y+13+B, 34, 21-B, .ink); r(X+4, Y+12+B, 26, 23-B, .soft); r(X+2, Y+15+B, 30, 17-B, .soft)
        r(d > 0 ? X+2 : X+30, Y+16+B, 2, 15-B, .mid); r(X+5, Y+33, 24, 2, .mid)
        if st { r(X+15, Y+7+B, 2, 3, .ink); r(X+18, Y+8+B, 2, 2, .ink) }
        else { r(X+7, Y+1, 20, 9, .ink); r(X+9, Y, 16, 2, .ink); r(X+9, Y+2, 16, 5, .mid); r(X+15, Y+2, 4, 4, .bg); r(X+16, Y+3, 2, 2, .ink); r(X + 3*d, Y+9, 34, 3, .ink) }
        r(X+5, Y+27, 3, 2, .mid); r(X+26, Y+27, 3, 2, .mid)

        let eyes = [X+9, X+20], blink = m != .no && m != .think && !still && t.truncatingRemainder(dividingBy: 4.7) < 0.13
        if st { for e in eyes { r(e, Y+20+B, 1, 1, .ink); r(e+1, Y+21+B, 3, 1, .ink); r(e+4, Y+20+B, 1, 1, .ink) } }
        else if m == .yes { for e in eyes { r(e, Y+21, 1, 2, .ink); r(e+1, Y+20, 3, 1, .ink); r(e+4, Y+21, 1, 2, .ink) } }
        else {
            let l = w ? d*2 : look.rounded()
            for (i, e) in eyes.enumerated() {
                if blink { r(e, Y+21, 5, 1, .ink); continue }
                let by = Y + (m == .ask || m == .think ? 15 : 17)
                if m == .no { r(e-1 + (i == 0 ? 4 : 0), by+1, 3, 2, .ink); r(e-1 + (i == 0 ? 0 : 2), by, 5, 2, .ink) }
                else { r(e-1, by - (m == .ask && i == 1 ? 1 : 0), 7, 2, .ink) }
                let h: Double = m == .no ? 3 : m == .ask ? 5 : 4
                r(e + l*0.8 + 0.5, m == .think ? Y+18 : Y+24-h, 4, h, .ink)
            }
        }
        if st { r(X+15, Y+27+B, 3, 2+B, .ink) }
        else { switch m {
            case .yes: r(X+13, Y+26, 2, 1, .ink); r(X+14, Y+27, 6, 1, .ink); r(X+19, Y+26, 2, 1, .ink)
            case .no: r(X+14, Y+27, 6, 1, .ink); r(X+13, Y+28, 1, 1, .ink); r(X+20, Y+28, 1, 1, .ink)
            case .think: r(X+16, Y+28, 4, 1, .ink)
            default: r(X+14, Y+28, 6, 1, .ink) } }
        if st { let k = still ? 0 : Double(Int(t*1.4) % 2); r(X+8, Y+37, 6, 5+k, .ink); r(X+20, Y+37, 6, 6-k, .ink) }
        else {
            let lf = f*3, up = reach ? 5.0 : 0
            r(X+7+lf, Y+37, 6, FL-Y-37-f, .ink); r(X+21-lf, Y+37, 6, FL-Y-37, .ink)
            r(X + (d > 0 ? 7+lf : 5+lf), FL-3-f, 8, 3, .ink); r(X + (d > 0 ? 21-lf : 19-lf), FL-3, 8, 3, .ink)
            r(d > 0 ? X+34 : X-3, Y+22-up, reach ? 6 : 3, 5, .ink)
            if hasKey { r.key(d > 0 ? X+39 : X-6, Y+26-up) }
        }
        if st && !still { for (o, big) in [(0.0, true), (0.5, false)] {
            let p = (t*0.4 + o).truncatingRemainder(dividingBy: 1), x = X+36+p*9, y = Y+16-p*11
            guard p < 0.9 else { continue }
            if big { r(x, y, 5, 1, .ink); r(x+3, y+1, 1, 1, .ink); r(x+2, y+2, 1, 1, .ink); r(x+1, y+3, 1, 1, .ink); r(x, y+4, 5, 1, .ink) }
            else { r(x, y, 3, 1, .ink); r(x+1, y+1, 1, 1, .ink); r(x, y+2, 3, 1, .ink) }
        } }
    }

    func drawCell(_ r: Pen, _ t: Double, _ cell: Cell, now: Date) {
        let CW = Double(CW), CH = Double(CH), ih = CH - 6, q = now < cell.shake && !still && Int(t*24) % 2 == 1 ? 1.0 : 0
        r(0, 2, CW, CH-2, .ink); r(2, 4, CW-4, ih, .bg)
        let bh = ((ih-3)*(1-cell.bar)).rounded() + 3
        if cell.out { r(5, ih-3, CW-10, 3, .soft); r(6, ih, 2, 4, .soft); r(CW-8, ih, 2, 4, .soft) }
        for b in CW < 24 ? [4, 10, 16] : [4, 9, CW-11, CW-6] { r(b+q, 4, 2, bh, .mid) }
        if !cell.out {
            legs(r, x: CW/2, y: CH-3, step: false, t)
            if cell.bar < 0.1 { r(2+q, CH-12, 3, 2, .ink); r(CW-5+q, CH-12, 3, 2, .ink) }
        }
        if cell.bar < 0.5 && !mini {
            r(2, 10, CW-4, 2, .mid)
            if cell.locked { let m = CW/2; r(m-4, 8, 8, 7, .ink); r(m-3, 5, 6, 3, .ink); r(m-1, 6, 2, 2, .bg); r(m-1, 10, 2, 3, .bg) }
        }
    }
    /// Every app gets the same little legs.
    func legs(_ r: Pen, x: Double, y: Double, step: Bool, _ t: Double, tone: Tone = .ink) {
        let f = step && !still ? Double(Int(t*10) % 2) : 0
        r(x-4+f, y-4, 2, 4, tone); r(x+2-f, y-4, 2, 4-f, tone)
    }
}
