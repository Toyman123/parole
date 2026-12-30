import FamilyControls
import SwiftUI

struct SettingsView: View {
    @Bindable var w: Warden
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var sure = false

    var body: some View {
        let t = w.tones
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack { Text("Settings").font(.onest(26, bold: true)).kerning(-0.6); Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44).background(t[.field], in: .circle) }.accessibilityLabel("Close").accessibilityIdentifier("close") }
                section("Color") {
                    LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        ForEach(Palette.all) { p in
                            let q = w.night ? p.night : p.day, on = p.id == w.paletteID
                            Button { withAnimation(.easeOut(duration: 0.25)) { w.paletteID = p.id } } label: {
                                VStack(spacing: 7) {
                                    ZStack(alignment: .bottom) { q[.bg]; MiniGuard(t: q).frame(width: 60, height: 50) }.frame(height: 66).clipShape(.rect(cornerRadius: 16, style: .continuous))
                                        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? t[.ink] : .clear, lineWidth: 3) }
                                    Text(p.name).font(.onest(14, bold: on))
                                }
                            }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("color-\(p.id)")
                        }
                    }
                }
                section("Locked up") {
                    if !w.apps.isEmpty {
                        LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 8), count: 5), spacing: 12) {
                            ForEach(w.apps) { a in VStack(spacing: 5) { AppIcon(app: a, side: 48); AppName(app: a).font(.onest(12)).lineLimit(1) } }
                        }
                    }
                    Button { picking = true } label: { Text("Change apps").font(.onest(16, bold: true)).frame(maxWidth: .infinity).frame(height: 50).background(t[.field], in: .capsule) }.buttonStyle(Press()).disabled(w.step == .open)
                        .opacity(w.step == .open ? 0.5 : 1).accessibilityIdentifier("change")
                }
                section("What you’re working toward") {
                    TextField("", text: $w.goals, prompt: Text("Get an internship, pass orgo").foregroundStyle(t[.quiet]), axis: .vertical).font(.onest(17)).lineLimit(2...4).padding(14).background(t[.field], in: .rect(cornerRadius: 18, style: .continuous)).accessibilityIdentifier("goals")
                    Text("The AI keeps this in mind when you ask for something.").font(.onest(14)).foregroundStyle(t[.quiet])
                }
                section("What you always put off") {
                    TextField("", text: $w.avoids, prompt: Text("Laundry, writing").foregroundStyle(t[.quiet]), axis: .vertical).font(.onest(17)).lineLimit(1...3).padding(14).background(t[.field], in: .rect(cornerRadius: 18, style: .continuous)).accessibilityIdentifier("avoids")
                    Text("He’ll push you to do these first.").font(.onest(14)).foregroundStyle(t[.quiet])
                }
                if !w.history.isEmpty {
                    section("What he remembers") {
                        ForEach(w.history.suffix(7).reversed()) { d in HStack { Text(d.name).font(.onest(15, bold: true)); Spacer(); Text(d.summary).font(.onest(15)).foregroundStyle(t[.quiet]) } }
                        Button { if sure { w.forget(); sure = false } else { sure = true } } label: { Text(sure ? "Really forget it all?" : "Forget everything").font(.onest(16, bold: true)).frame(maxWidth: .infinity).frame(height: 50).background(t[.field], in: .capsule) }.buttonStyle(Press()).accessibilityIdentifier("forget")
                    }
                }
                section("Who’s deciding") {
                    Text(brain).font(.onest(15)).foregroundStyle(t[.quiet])
                }
            }.padding(20).padding(.bottom, 20)
        }
        .background(t[.card].ignoresSafeArea()).foregroundStyle(t[.ink]).tint(t[.ink]).preferredColorScheme(w.night ? .dark : .light)
        .scrollDismissesKeyboard(.interactively).dynamicTypeSize(...DynamicTypeSize.xLarge)
        .modifier(AppPicking(w: w, on: $picking))
    }
    private func section(_ s: String, @ViewBuilder _ c: () -> some View) -> some View { VStack(alignment: .leading, spacing: 12) { Text(s).font(.onest(17, bold: true)); c() } }
    private var brain: String {
        let last = JudgePanel.lastUsed
        let sends = ClaudeJudge.configured() != nil ? " What you type, your list and your goals are sent to Claude." : ""
        switch last {
        case "ClaudeJudge": return "Claude made the last call." + sends
        case "DeviceJudge": return "Apple’s AI on this phone made the last call, with a few fixed rules." + (sends.isEmpty ? " Nothing you type leaves it." : sends)
        case "RuleJudge": return (DeviceJudge.help ?? "Simple rules made the last call, because the AI didn’t answer.") + sends
        default:
            if !sends.isEmpty { return "Claude." + sends }
            return DeviceJudge.isAvailable ? "Apple’s AI, on this phone. Nothing you type leaves it." : (DeviceJudge.help ?? "Simple rules.")
        }
    }
}

/// Just his face, for the color swatches.
struct MiniGuard: View {
    let t: Tones
    var body: some View {
        Canvas { c, size in
            let r = Pen(c: c, s: size.width / 40, t: t)
            r(5, 10, 30, 27, .line); r(3, 13, 34, 24, .line); r(7, 12, 26, 23, .face); r(5, 15, 30, 22, .face)
            r(10, 1, 20, 9, .line); r(12, 0, 16, 2, .line); r(12, 2, 16, 5, .cap); r(18, 2, 4, 4, .badge); r(19, 3, 2, 2, .line); r(6, 9, 34, 3, .line)
            for e in [12.0, 23.0] { r(e-1, 17, 7, 2, .line); r(e+1, 20, 4, 4, .line) }
            r(17, 28, 6, 1, .line); r(8, 27, 3, 2, .cheek); r(29, 27, 3, 2, .cheek)
        }.accessibilityHidden(true)
    }
}

/// Shows iOS's own app picker, or App Store search in the demo.
struct AppPicking: ViewModifier {
    let w: Warden
    @Binding var on: Bool
    @State private var selection = FamilyActivitySelection()
    @State private var system = false
    @State private var problem: String?
    func body(content: Content) -> some View {
        #if DEMO
        content.sheet(isPresented: $on) { StorePicker(w: w) }
        #else
        content
            .onChange(of: on) { _, v in
                guard v else { return }
                on = false
                Task { problem = await Blocker.authorize(); if problem == nil { selection = FamilyActivitySelection(w.apps); system = true } }
            }
            .familyActivityPicker(isPresented: $system, selection: $selection)
            .onChange(of: system) { _, v in if !v { Task { w.setApps(selection.merged(into: w.apps, names: await Blocker.names())) } } }
            .alert("Can’t lock yet", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
        #endif
    }
}

struct StorePicker: View {
    let w: Warden
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @State private var found: [StoreApp] = []
    @State private var chosen: [GuardedApp] = []
    @State private var failed = false
    var body: some View {
        let t = w.tones
        VStack(spacing: 0) {
            HStack { Text("Who’s getting locked up?").font(.onest(22, bold: true)).kerning(-0.5); Spacer() }.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 14)
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(t[.quiet]); TextField("", text: $q, prompt: Text("Any app").foregroundStyle(t[.quiet])).font(.onest(17)).autocorrectionDisabled().accessibilityIdentifier("search") }
                .padding(.horizontal, 16).frame(height: 50).background(t[.field], in: .capsule).padding(.horizontal, 16)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if failed { Text("Couldn’t reach the App Store. Check your connection.").font(.onest(16)).foregroundStyle(t[.quiet]).padding(24) }
                    let kept = q.isEmpty ? chosen.filter { c in !found.contains { $0.guarded.id == c.id } } : []
                    ForEach(kept + found.map(\.guarded)) { a in
                        let on = chosen.contains { $0.id == a.id }
                        Button { if on { chosen.removeAll { $0.id == a.id } } else { chosen.append(a) } } label: {
                            HStack(spacing: 14) { AppIcon(app: a, side: 44); Text(a.name ?? "").font(.onest(17)).lineLimit(1); Spacer()
                                Image(systemName: on ? "lock.fill" : "lock.open").font(.system(size: 17, weight: .bold)).foregroundStyle(on ? t[.card] : t[.quiet]).frame(width: 38, height: 38).background(on ? t[.ink] : t[.field], in: .circle) }
                                .padding(.horizontal, 20).frame(height: 62).contentShape(.rect)
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("pick-\(a.name ?? "")")
                    }
                }.padding(.vertical, 8)
            }.scrollDismissesKeyboard(.immediately)
            Button { w.setApps(chosen); dismiss() } label: { Text(chosen.isEmpty ? "Pick at least one" : "Lock up \(chosen.count)").font(.onest(17, bold: true)).frame(maxWidth: .infinity).frame(height: 54).background(t[.ink], in: .capsule).foregroundStyle(t[.card]) }
                .buttonStyle(Press()).disabled(chosen.isEmpty).opacity(chosen.isEmpty ? 0.4 : 1).padding(16).accessibilityIdentifier("lockup")
        }
        .background(t[.card].ignoresSafeArea()).foregroundStyle(t[.ink]).preferredColorScheme(w.night ? .dark : .light)
        .onAppear { chosen = w.apps }
        .task(id: q) {
            if !q.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            do { let r = q.isEmpty ? try await StoreApp.suggestions() : try await StoreApp.search(q); if !Task.isCancelled { found = r; failed = false } }
            catch { if !Task.isCancelled { failed = true } }
        }
    }
}
