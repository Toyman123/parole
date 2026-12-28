import ManagedSettings
import ManagedSettingsUI
import UIKit

/// The screen iOS shows in place of a locked app.
final class ShieldScreen: ShieldConfigurationDataSource {
    private func screen(_ name: String?) -> ShieldConfiguration {
        let s = Shared.load(), t = Palette.tones(s.paletteID, night: s.night ?? false)
        let ink = UIColor(hex: t.ink), bg = UIColor(hex: t.bg)
        let ready = s.hasCheckedIn(now: .now)
        let sub = !ready ? "New day. Tell me what you have to do, then we’ll talk." : s.nextTask.map { "\u{201C}\($0)\u{201D} first. Or come talk me into it." } ?? "Tell me what you have to do today first."
        return ShieldConfiguration(backgroundBlurStyle: nil, backgroundColor: bg, icon: UIImage(named: "Guard"),
                                   title: .init(text: name.map { "\($0)? Not yet." } ?? "Not yet.", color: ink),
                                   subtitle: .init(text: sub, color: ink),
                                   primaryButtonLabel: .init(text: ready ? "Talk to the guard" : "Check in", color: UIColor(hex: t.card)), primaryButtonBackgroundColor: ink,
                                   secondaryButtonLabel: .init(text: "Never mind", color: ink))
    }
    override func configuration(shielding application: Application) -> ShieldConfiguration { screen(application.localizedDisplayName) }
    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { screen(application.localizedDisplayName) }
    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { screen(webDomain.domain) }
    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { screen(webDomain.domain) }
}
