import Combine
import SwiftUI

extension Font {
    static func onest(_ s: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "Onest-Bold" : "Onest-Medium", size: s, relativeTo: .body) }
    static func typed(_ s: CGFloat) -> Font { .custom("CourierPrime-Bold", size: s, relativeTo: .body) }
    static func penned(_ s: CGFloat) -> Font { .custom("ReenieBeanie", size: s, relativeTo: .body) }
}

struct HomeView: View {
    @Bindable var w: Warden
    @FocusState private var typing: Bool
    @State private var sheet = false
    @State private var sure = false
    @State private var picking = false
    @Environment(\.displayScale) private var scale
    private let minute = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        let t = w.tones
        GeometryReader { g in
            let tight = g.size.height < 600
            VStack(spacing: 0) {
                if !tight { header(t).background { wallTop(t).ignoresSafeArea(edges: .top) } }
                // Reserve room for the timer and three tasks, so the cells don't change size when those appear.
                StageView(w: w, smallest: g.size.height - (tight ? 0 : 48) - 88 - (tight ? 0 : g.size.height < 700 ? 98 : 140) - 60 - (t.accents == nil || tight ? 0 : 36))
                    .background { if tight { wallTop(t, room: w.stage.height).ignoresSafeArea(edges: .top) } else { t[.ground] } }
                    .onTapGesture { typing = false }
                card(t, tight: tight, tall: g.size.height >= 700)
            }
        }
        .background { t[t.accents == nil ? .card : .floorTone].ignoresSafeArea() }
        .foregroundStyle(t[.ink]).tint(t[.ink])
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onReceive(minute) { _ in w.tick() }
        .onChange(of: w.focusAsked) { typing = true }
        .onChange(of: w.offDuty) { _, off in if off { typing = false } }
        .onChange(of: w.step) { _, s in if s == .open || s == .idle { typing = false } }
        .sheet(isPresented: $sheet) { SettingsView(w: w) }
        .modifier(AppPicking(w: w, on: $picking))
        .preferredColorScheme(w.night ? .dark : .light)
        .animation(.easeOut(duration: 0.24), value: w.step == .open)
        .task { await w.patrol() }
    }

    /// The wall behind the clock and buttons, lined up with the room below.
    private func wallTop(_ t: Tones, room: CGFloat = 0) -> some View {
        let st = w.stage
        return t[.bg].overlay { Canvas { c, size in var c = c; let up = max(0, size.height - room); c.translateBy(x: 0, y: up); st.drawWall(Pen(c: c, s: st.S, t: t), above: Double(up / st.S)) } }.overlay { if t.accents != nil { Grain() } }.clipped()
    }

    private func header(_ t: Tones) -> some View {
        HStack(spacing: 0) {
            if w.step != .setup && w.step != .plan {
                Button(sure ? "Clear today’s list?" : "New day") {
                    if sure { sure = false; w.newDay() } else { sure = true; Task { try? await Task.sleep(for: .seconds(3)); sure = false } }
                }
                .font(.onest(15, bold: true)).frame(height: 44).accessibilityIdentifier("newday")
            }
            Spacer()
            #if DEMO
            if w.step == .open, w.end != nil { Button("Skip ahead (demo)") { w.skipAhead() }.font(.onest(13)).underline().frame(height: 44).padding(.trailing, 8).accessibilityIdentifier("skip") }
            #endif
            Button { withAnimation(.easeOut(duration: 0.25)) { w.night.toggle() } } label: { Image(systemName: w.night ? "sun.max.fill" : "moon.fill").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                .accessibilityLabel(w.night ? "Switch to day" : "Switch to night").accessibilityIdentifier("night")
            Button { sheet = true } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                .accessibilityLabel("Settings").accessibilityIdentifier("settings")
        }
        .padding(.leading, 18).padding(.trailing, 8).frame(height: 48)
    }

    private func card(_ t: Tones, tight: Bool, tall: Bool) -> some View {
        let paper = t.accents != nil
        return VStack(spacing: paper ? 6 : 8) {
            if w.step == .open, let a = w.openApp { openRow(a, t).transition(.opacity.combined(with: .move(edge: .bottom))) }
            if w.step == .setup {
                Text("He keeps your apps locked. To get one out, tell him what you have to do and why you need it.")
                    .font(.onest(16)).foregroundStyle(t[.quiet]).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 6)
                if let help = DeviceJudge.help { Text(help).font(.onest(14)).foregroundStyle(t[.quiet]).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.bottom, 6) }
                Button { picking = true } label: { Text("Choose apps to lock").font(.onest(17, bold: true)).frame(maxWidth: .infinity).frame(height: 54).background(t[.go], in: .rect(cornerRadius: paper ? 3 : 27)).foregroundStyle(t[.goInk]) }
                    .buttonStyle(Press()).accessibilityIdentifier("choose")
            } else {
                if !tight || w.step == .plan && !typing { list(t).frame(maxHeight: tall ? 176 : 88).fixedSize(horizontal: false, vertical: true) }
                input(t)
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        .modifier(Sheet(t: t, st: w.stage, flat: typing))
    }

    private func openRow(_ a: GuardedApp, _ t: Tones) -> some View {
        HStack(spacing: 10) {
            if t.accents == nil { AppIcon(app: a, side: 34) }
            if let end = w.end {
                TimelineView(.periodic(from: .now, by: 1)) { c in
                    let s = max(0, Int(end.timeIntervalSince(c.date).rounded(.up)))
                    Text(String(format: "%d:%02d", s / 60, s % 60)).font(t.accents == nil ? .onest(32, bold: true) : .typed(30)).monospacedDigit().kerning(-1.2).fixedSize().padding(.horizontal, t.accents == nil ? 0 : 6).foregroundStyle(t.accents == nil ? t[.ink] : t[.line]).background(t.accents == nil ? .clear : Color(hex: 0xffd977))
                }.accessibilityIdentifier("timer")
            }
            VStack(alignment: .leading, spacing: 1) {
                AppName(app: a).font(.onest(15, bold: true))
                Text(w.reason).font(.onest(14)).foregroundStyle(t[.quiet])
            }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Button("Lock it up") { w.lockUp() }.font(.onest(16, bold: true)).padding(.horizontal, 16).frame(height: 44).background(t[.go], in: .rect(cornerRadius: t.accents == nil ? 22 : 3)).foregroundStyle(t[.goInk]).buttonStyle(Press()).fixedSize().accessibilityIdentifier("lock")
        }
        .padding(.horizontal, 4).frame(height: 52).overlay(alignment: .bottom) { if t.accents != nil { t[.ink].frame(height: 1.5) } }
    }

    private func list(_ t: Tones) -> some View {
        let paper = t.accents != nil
        return ScrollView {
            VStack(spacing: 0) {
                if paper, !w.tasks.isEmpty { Text("Today’s list").font(.onest(16, bold: true)).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading).accessibilityAddTraits(.isHeader) }
                if w.step == .plan {
                    Text(w.intro != nil ? "Two quick questions so I know you. You can say “skip”." : "Apps stay locked until you tell me. After that, I decide from what your day looks like.").font(.onest(16)).foregroundStyle(t[.quiet]).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                }
                ForEach(w.tasks) { x in
                    HStack(spacing: 0) {
                        Button { w.toggle(x.id) } label: {
                            HStack(spacing: 13) {
                                if paper { Box(done: x.done, t: t) } else { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(x.done ? t[.go] : .clear).strokeBorder(x.done ? t[.go] : t[.quiet], lineWidth: 2).frame(width: 24, height: 24)
                                    .overlay { if x.done { Image(systemName: "checkmark").font(.system(size: 13, weight: .black)).foregroundStyle(t[.goInk]).transition(.scale) } } }
                                Text(x.title).font(.onest(17)).strikethrough(x.done).foregroundStyle(x.done ? t[.quiet] : t[.ink]).multilineTextAlignment(.leading).lineLimit(2)
                                Spacer(minLength: 0)
                                Text(x.detail).font(.onest(14)).foregroundStyle(x.isLate(.now) ? t[.ink] : t[.quiet]).fixedSize()
                            }.frame(minHeight: 44).contentShape(.rect)
                        }.accessibilityAddTraits(x.done ? .isSelected : []).accessibilityIdentifier("task-\(x.title)")
                        Button { w.remove(x.id) } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(t[.quiet].opacity(0.75)).frame(width: 44, height: 44).contentShape(.rect) }
                            .accessibilityLabel("Remove \(x.title)").accessibilityIdentifier("remove-\(x.title)")
                    }.overlay(alignment: .bottom) { if paper { t[.rule].frame(height: 1) } }
                }
                if !w.tasks.isEmpty, w.tasks.count < Verdict.maxTasks {
                    Button { w.startAdding() } label: { HStack(spacing: 13) { Image(systemName: "plus").font(.system(size: 15, weight: .bold)).frame(width: 24); Text("Add something").font(.onest(17)); Spacer() }.foregroundStyle(t[.quiet]).frame(minHeight: 44).contentShape(.rect) }
                        .accessibilityIdentifier("add")
                }
            }.padding(.leading, 4).animation(.snappy(duration: 0.2), value: w.tasks)
        }
        .scrollBounceBehavior(.basedOnSize).buttonStyle(.plain)
    }

    private func input(_ t: Tones) -> some View {
        let paper = t.accents != nil
        return HStack(spacing: paper ? 10 : 0) {
            TextField("", text: $w.draft, prompt: Text(w.placeholder).foregroundStyle(t[.quiet])).font(.onest(17)).focused($typing).submitLabel(.send).onSubmit(send)
                .frame(maxHeight: .infinity).accessibilityLabel("Talk to the guard").accessibilityIdentifier("say")
                .padding(.horizontal, paper ? 8 : 0).background { if paper { if typing { RoundedRectangle(cornerRadius: 3).fill(t[.field]).strokeBorder(t[.ink], lineWidth: 2) } else { VStack { Spacer(); t[.ink].frame(height: 1.5) } } } }
            if w.undoable != nil { Button("Undo") { w.undo() }.font(.onest(15, bold: true)).padding(.horizontal, 12).frame(height: 44).accessibilityIdentifier("undo") }
            Button(action: send) {
                if paper { Text(w.asking ? "Ask" : "Send").font(.onest(17, bold: true)).foregroundStyle(t[.goInk]).padding(.horizontal, 18).frame(height: 46).background(t[.go], in: .rect(cornerRadius: 3)).fixedSize() }
                else { Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(t[.goInk]).frame(width: 44, height: 44).background(t[.go], in: .circle) }
            }.buttonStyle(Press()).accessibilityLabel("Send").accessibilityIdentifier("send")
        }
        .padding(.leading, paper ? 0 : 20).padding(.trailing, paper ? 0 : 5).frame(height: paper ? 46 : 54).background(paper ? .clear : t[.field], in: .capsule)
        .overlay { if typing, !paper { Capsule().strokeBorder(t[.ink], lineWidth: 2.5) } }
    }
    private func send() { let s = w.draft; w.draft = ""; let planned = w.step == .plan; w.send(s); typing = !w.offDuty && !(planned && w.step != .plan) }
}

/// The panel under the room: a rounded card, or a sheet of paper lying on the floor.
struct Sheet: ViewModifier {
    let t: Tones, st: Stage, flat: Bool
    func body(content: Content) -> some View {
        if t.accents == nil {
            content.background(t[.card], in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous))
                .background(alignment: .top) { Rectangle().fill(t[.ground]).frame(height: 28) }
        } else {
            content
                .background { Rectangle().fill(t[.card]).clipShape(.rect(cornerRadius: 3)).shadow(color: .black.opacity(0.35), radius: 1.5, y: 1).shadow(color: .black.opacity(0.45), radius: 14, y: 10) }
                .padding(.horizontal, 12).padding(.top, -6).padding(.bottom, flat ? 6 : 10)
                .background { Canvas { c, size in st.drawFloor(Pen(c: c, s: st.S, t: t), height: Double(size.height / st.S) + 1) }.ignoresSafeArea() }
        }
    }
}
/// The same film grain as on the website.
struct Grain: View { var body: some View { Image("Grain").resizable(resizingMode: .tile).blendMode(.softLight).opacity(0.2).allowsHitTesting(false).accessibilityHidden(true) } }

/// A square box, ticked by hand. The small X next to a task means remove, so done is a tick.
struct Box: View {
    let done: Bool, t: Tones
    var body: some View {
        Rectangle().fill(t[.field]).strokeBorder(t[.ink], lineWidth: 1.5).frame(width: 24, height: 24)
            .overlay { if done { Path { $0.move(to: .init(x: 5, y: 12.5)); $0.addLine(to: .init(x: 10, y: 18)); $0.addLine(to: .init(x: 19.5, y: 5.5)) }.stroke(t[.ink], lineWidth: 2.5).transition(.opacity) } }
    }
}

struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.95 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed) } }

// MARK: The room

struct StageView: View {
    let w: Warden, smallest: CGFloat
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var bubble = CGSize.zero

    var body: some View {
        let st = w.stage, t = w.tones
        GeometryReader { g in
            let S = st.S, bottom = CGFloat(st.H - 8 - 44) * S - 12
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1/30, paused: st.still)) { c in
                    Canvas { ctx, _ in st.drawRoom(Pen(c: ctx, s: S, t: t), c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10000), night: w.night, now: c.date) }
                }.accessibilityHidden(true)
                cells(t)
                walker(t)
                if st.keyFlying { Canvas { ctx, _ in Pen(c: ctx, s: S, t: t).key(st.kx, st.ky, flat: Int(st.ky / 9) % 2 == 0) }.allowsHitTesting(false) }
                if t.accents != nil { Grain() }
                talk(t, width: g.size.width, bottom: bottom)
            }
            .onChange(of: g.size, initial: true) { st.still = reduce || ProcessInfo.processInfo.arguments.contains("-still"); fit(g.size) }
            .onChange(of: smallest) { fit(g.size) }
            .onChange(of: w.apps.count) { fit(g.size) }
        }
        .clipped()
    }
    private func fit(_ s: CGSize) { w.stage.resize(s, smallest: smallest, scale: scale, count: w.apps.count) }

    private func cells(_ t: Tones) -> some View {
        let st = w.stage, S = st.S
        return ScrollViewReader { sv in
            ScrollView(.horizontal) {
                HStack(spacing: S) {
                    ForEach(w.apps) { a in
                        CellView(w: w, app: a, t: t).id(a.id)
                    }
                }.padding(.horizontal, CGFloat(st.cellStart) * S)
            }
            .scrollIndicators(.hidden).scrollDisabled(w.apps.count <= 5)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in st.scroll = x }
            .onChange(of: w.selected) { _, id in if let id, w.apps.count > 5 { withAnimation(.easeOut(duration: 0.25)) { sv.scrollTo(id, anchor: .center) } } }
        }
        .frame(height: CGFloat(st.CH) * S + 26)
    }

    @ViewBuilder private func walker(_ t: Tones) -> some View {
        let st = w.stage, S = st.S
        if let id = st.walker, let a = w.apps.first(where: { $0.id == id }) {
            TimelineView(.animation(minimumInterval: 1/30, paused: !st.stepping)) { c in
                let time = c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
                Walker(app: a, st: st, t: t, time: time)
            }
            .position(x: CGFloat(st.ax) * S, y: CGFloat(st.ay - 9) * S).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func talk(_ t: Tones, width: CGFloat, bottom: CGFloat) -> some View {
        let S = w.stage.S, gx = CGFloat(w.stage.gx) * S
        let x = max(10, min(width - bubble.width - 10, gx - bubble.width / 2)), tail = max(22, min(bubble.width - 22, gx - x))
        let small = w.stage.H < 105
        return ZStack(alignment: .bottomLeading) {
            Color.clear
            VStack(alignment: .leading, spacing: 8) {
                if !w.mine.isEmpty, !small, t.accents != nil {
                    Text(w.mine).font(.penned(25)).foregroundStyle(t[.mineInk]).lineLimit(1).padding(.horizontal, 13).padding(.top, 4).padding(.bottom, 3).background { Rectangle().fill(t[.mine]).clipShape(.rect(cornerRadius: 3)).shadow(color: .black.opacity(0.35), radius: 2, y: 2) }.rotationEffect(.degrees(1.2)).frame(maxWidth: width * 0.8, alignment: .trailing).frame(width: width - 14, alignment: .trailing)
                } else if !w.mine.isEmpty, !small {
                    Text(w.mine).font(.onest(15)).foregroundStyle(t[.mineInk]).lineLimit(1).padding(.horizontal, 13).padding(.vertical, 8).background(t[.mine], in: .capsule).frame(maxWidth: width * 0.72, alignment: .trailing).frame(width: width - 12, alignment: .trailing)
                }
                Text(w.line).font(t.accents != nil ? .typed(small ? 15 : 17.5) : .onest(small ? 15 : 18, bold: true)).kerning(-0.2).foregroundStyle(t[.sayInk]).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 15).padding(.vertical, small ? 7 : 10)
                    .background {
                        ZStack(alignment: .bottomLeading) {
                            RoundedRectangle(cornerRadius: t.accents != nil ? 3 : 18, style: .continuous).fill(t[.say]).shadow(color: .black.opacity(t.accents != nil ? 0.35 : 0), radius: 2, y: 2)
                            Tail().fill(t[.say]).frame(width: 16, height: 9).offset(x: tail - 8, y: 8)
                        }
                    }
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { bubble = $0 }
                    .frame(maxWidth: t.accents != nil ? min(width * 0.86, 350) : min(width * 0.8, 300), alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .offset(x: x).opacity(w.lineShown ? 1 : 0)
                    .id(w.line).transition(.scale(scale: 0.95, anchor: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("line")
            }
            .animation(.easeOut(duration: 0.18), value: w.line).animation(.easeOut(duration: 0.14), value: w.lineShown)
        }
        .frame(height: max(0, bottom)).allowsHitTesting(false)
    }
}

struct Tail: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: .zero); $0.addLine(to: .init(x: r.maxX, y: 0)); $0.addLine(to: .init(x: r.midX, y: r.maxY)); $0.closeSubpath() } } }

struct Walker: View {
    let app: GuardedApp, st: Stage, t: Tones, time: Double
    var body: some View {
        let S = st.S, up = st.stepping && !st.still && Int(time * 10) % 2 == 0
        ZStack(alignment: .top) {
            Canvas { c, _ in st.legs(Pen(c: c, s: S, t: t), x: 9, y: 18, step: st.stepping, time, tone: st.doorOpen && st.ax >= Double(st.W - 14) ? (t.accents != nil ? .leg : t.value(.ink) > t.value(.bg) ? .ink : .bg) : .line) }
            Group { if t.accents != nil { AppTile(app: app, S: S, t: t) } else { AppIcon(app: app, side: 13 * S).padding(S / 2).background(t[.rim], in: RoundedRectangle(cornerRadius: 3.4 * S, style: .continuous)) } }.offset(y: up ? 0 : S)
        }.frame(width: 18 * S, height: 18 * S)
    }
}

struct CellView: View {
    let w: Warden, app: GuardedApp, t: Tones
    var body: some View {
        let st = w.stage, S = st.S, cell = st.cells[app.id] ?? .init(), on = w.selected == app.id, plate = t.accents != nil
        return Button { w.tap(app.id) } label: {
            VStack(spacing: 4) {
                TimelineView(.animation(minimumInterval: 1/20, paused: st.still)) { c in
                    let time = c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10000)
                    let phase = (time + Double(abs(app.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % 7)).truncatingRemainder(dividingBy: 7.1)
                    let bob = !st.still && phase < 0.7 && Int(time * 8) % 2 == 0
                    ZStack(alignment: .bottom) {
                        Canvas { ctx, _ in st.drawCell(Pen(c: ctx, s: S, t: t), time, cell, now: c.date) }
                        if !cell.out {
                            Group { if plate { AppTile(app: app, S: S, t: t) } else { AppIcon(app: app, side: 13 * S).padding(S / 2).background(t[.rim], in: RoundedRectangle(cornerRadius: 3.4 * S, style: .continuous)) } }
                                .offset(x: c.date < cell.shake && !st.still ? (Int(time * 24) % 2 == 0 ? S : -S) : 0, y: -S * (bob ? 7 : 6))
                        }
                    }
                }
                .frame(width: CGFloat(st.CW) * S, height: CGFloat(st.CH) * S)
                AppName(app: app).font(plate ? .typed(12.5) : .onest(12.5, bold: true)).kerning(-0.3).lineLimit(1).minimumScaleFactor(0.85)
                    .foregroundStyle(plate ? (on ? Color(hex: t.accents!.line) : t[.rim]) : on ? t[.bg] : t[.ink]).padding(.horizontal, 5).frame(maxWidth: CGFloat(st.CW) * S).frame(height: 20)
                    .background(plate ? (on ? t[.metal] : t[.line]) : on ? t[.ink] : .clear, in: .rect(cornerRadius: plate ? 2 : 10))
            }.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(cell.out ? "Out" : w.offDuty ? "Free to take" : "Locked").accessibilityIdentifier("cell-\(app.name ?? app.id)")
    }
}
