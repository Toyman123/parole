import SwiftUI
import UIKit

/// Extra colors for a theme that isn't all one hue. Themes without them draw everything from their seven tones.
struct Accents: Equatable {
    /// Outlines in the drawing. Text keeps using `ink`.
    let line: UInt32
    /// Edges of cells, door and table, so they stay visible on a dark wall.
    let frame: UInt32
    let brass, cap, face, shade, cheek: UInt32
    let hole, bar, edge, leg, rim: UInt32
    let wall, mortar, lit, base, floor, plank, glass: UInt32
    let glow: UInt32, glowing, dusk: Double
    let say, sayInk, mine, mineInk: UInt32
    /// Main buttons.
    let go, goInk: UInt32
    /// Lines between tasks.
    let rule: UInt32
}

struct Tones: Equatable {
    let ink, mid, soft, bg, card, field, quiet: UInt32
    var accents: Accents? = nil
    subscript(_ t: Tone) -> Color { Color(hex: value(t)) }
    func value(_ t: Tone) -> UInt32 {
        let a = accents
        return switch t {
        case .ink: ink; case .mid: mid; case .soft: soft; case .bg: bg; case .card: card; case .field: field; case .quiet: quiet
        case .line: a?.line ?? ink; case .shadow: a?.plank ?? bg; case .cap: a?.cap ?? mid; case .face: a?.face ?? soft; case .shade: a?.shade ?? mid; case .cheek: a?.cheek ?? mid
        case .badge: a?.brass ?? bg; case .metal: a?.brass ?? ink; case .keyhole: a?.line ?? bg
        case .hole: a?.hole ?? bg; case .bar: a?.bar ?? mid; case .edge: a?.edge ?? mid; case .leg: a?.leg ?? ink; case .rim: a?.rim ?? ink; case .bench: a?.shade ?? soft
        case .wood: a?.base ?? mid; case .glass: a?.glass ?? soft; case .dial: a?.rim ?? bg
        case .ground: a?.plank ?? bg; case .say: a?.say ?? ink; case .sayInk: a?.sayInk ?? bg; case .mine: a?.mine ?? card; case .mineInk: a?.mineInk ?? ink; case .go: a?.go ?? ink; case .goInk: a?.goInk ?? card; case .frame: a?.frame ?? ink; case .sun: a == nil ? soft : 0xffe3a3; case .capSun: a == nil ? mid : 0x7fb3a6; case .rule: a?.rule ?? field; case .floorTone: a?.floor ?? card
        }
    }
}
enum Tone: CaseIterable {
    case ink, mid, soft, bg, card, field, quiet
    case line, shadow, cap, face, shade, cheek, badge, metal, keyhole, hole, bar, edge, leg, rim, bench, wood, glass, dial, ground, say, sayInk, mine, mineInk, go, goInk, frame, sun, capSun, rule, floorTone
}

struct Palette: Identifiable, Equatable {
    let id, name: String
    let day, night: Tones

    static let all: [Palette] = [
        // The guardroom on troy-goetz.vercel.app: brick, brass and evening sun. At night, one lamp.
        // The guard himself is the same pixels and colors as there, day and night.
        .init(id: "brick", name: "Brick",
              day: .init(ink: 0x24150c, mid: 0x6d432a, soft: 0xa8703c, bg: 0xca9c68, card: 0xf7eeda, field: 0xfbf5e6, quiet: 0x664d39,
                         accents: .init(line: 0x24150c, frame: 0x24150c, brass: 0xe5b455, cap: 0x2f625e, face: 0xdcb071, shade: 0xa8703c, cheek: 0xcf7d4b,
                                        hole: 0x38210f, bar: 0x8c5c35, edge: 0xb98650, leg: 0x24150c, rim: 0xfbf0d8,
                                        wall: 0xb08050, mortar: 0x9a6b3f, lit: 0xbd8d5a, base: 0x6d432a, floor: 0x54331f, plank: 0x452817, glass: 0xffdc90,
                                        glow: 0xffc468, glowing: 0.42, dusk: 0.34, say: 0xfbf5e6, sayInk: 0x2b1a10, mine: 0xf7eeda, mineInk: 0x1d3f8f, go: 0x2b1a10, goInk: 0xf7eeda,
                                        rule: 0xcdb98f)),
              night: .init(ink: 0xf6dfb4, mid: 0xb3834f, soft: 0x4a2f1c, bg: 0x2b1a10, card: 0x2a1b13, field: 0x3d2a20, quiet: 0xcbb08c,
                         accents: .init(line: 0x24150c, frame: 0x654227, brass: 0xe5b455, cap: 0x2f625e, face: 0xdcb071, shade: 0xa8703c, cheek: 0xcf7d4b,
                                        hole: 0x120a05, bar: 0x6b4526, edge: 0x916238, leg: 0x916238, rim: 0xf0dcb4,
                                        wall: 0x2b1a10, mortar: 0x22140b, lit: 0x372315, base: 0x3a2417, floor: 0x1a0f08, plank: 0x120a05, glass: 0x5d7f8c,
                                        glow: 0xffa640, glowing: 0.42, dusk: 0.5, say: 0xf6e6c6, sayInk: 0x24150c, mine: 0xf6e6c6, mineInk: 0x1d3f8f, go: 0xf6dfb4, goInk: 0x24150c,
                                        rule: 0x5a4030))),
        .init(id: "moss", name: "Moss",
              day: .init(ink: 0x1b2114, mid: 0x5c6b3d, soft: 0x9aaa66, bg: 0xc3cf8d, card: 0xf8faf0, field: 0xe8edd6, quiet: 0x59614b),
              night: .init(ink: 0xd9efb2, mid: 0x7f9a58, soft: 0x2b3820, bg: 0x0c100a, card: 0x181d14, field: 0x262d20, quiet: 0xa9b596)),
        .init(id: "peach", name: "Peach",
              day: .init(ink: 0x2b1712, mid: 0x8a4b36, soft: 0xdb9270, bg: 0xf5c6a4, card: 0xfff8f2, field: 0xf8e6da, quiet: 0x71543f),
              night: .init(ink: 0xffd0b0, mid: 0xb97353, soft: 0x44281d, bg: 0x130b08, card: 0x211511, field: 0x32211b, quiet: 0xc7a592)),
        .init(id: "sky", name: "Sky",
              day: .init(ink: 0x13203a, mid: 0x3f5f93, soft: 0x81a4d3, bg: 0xb5d1ee, card: 0xf5f9fe, field: 0xdfeaf7, quiet: 0x4d5f78),
              night: .init(ink: 0xc0dcff, mid: 0x5c86c4, soft: 0x1c2c47, bg: 0x070b13, card: 0x111826, field: 0x1d2739, quiet: 0x9db1cd)),
        .init(id: "lilac", name: "Lilac",
              day: .init(ink: 0x221a38, mid: 0x62509a, soft: 0xa391d2, bg: 0xd1c6ef, card: 0xfaf8ff, field: 0xe9e3f8, quiet: 0x5f5777),
              night: .init(ink: 0xdccfff, mid: 0x8a76c9, soft: 0x2d2447, bg: 0x0c0914, card: 0x191427, field: 0x282138, quiet: 0xb3a7cf)),
        .init(id: "rose", name: "Rose",
              day: .init(ink: 0x351526, mid: 0x934068, soft: 0xdb8bae, bg: 0xf5c1d5, card: 0xfff6fa, field: 0xfae1ec, quiet: 0x775163),
              night: .init(ink: 0xffcbe0, mid: 0xc06791, soft: 0x45202f, bg: 0x13080d, card: 0x221218, field: 0x341d27, quiet: 0xcba0b3)),
        .init(id: "paper", name: "Paper",
              day: .init(ink: 0x1a1a1a, mid: 0x61615c, soft: 0xa6a69f, bg: 0xd9d9d1, card: 0xfafaf7, field: 0xebebe4, quiet: 0x5c5c58),
              night: .init(ink: 0xecece6, mid: 0x8b8b85, soft: 0x2c2c2a, bg: 0x0b0b0b, card: 0x181818, field: 0x272726, quiet: 0xafafa8)),
    ]
    static func tones(_ id: String?, night: Bool) -> Tones {
        let p = all.first { $0.id == id } ?? all[0]
        return night ? p.night : p.day
    }
}

extension Color { init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) } }
extension UIColor {
    convenience init(hex: UInt32) { self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
}
