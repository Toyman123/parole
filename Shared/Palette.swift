import SwiftUI
import UIKit

struct Tones: Equatable {
    let ink, mid, soft, bg, card, field, quiet: UInt32
    subscript(_ t: Tone) -> Color { Color(hex: value(t)) }
    func value(_ t: Tone) -> UInt32 {
        switch t { case .ink: ink; case .mid: mid; case .soft: soft; case .bg: bg; case .card: card; case .field: field; case .quiet: quiet }
    }
}
enum Tone: CaseIterable { case ink, mid, soft, bg, card, field, quiet }

struct Palette: Identifiable, Equatable {
    let id, name: String
    let day, night: Tones

    static let all: [Palette] = [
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
