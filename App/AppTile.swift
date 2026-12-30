import SwiftUI

/// An app as a square tile with a dark edge, 14 art pixels wide. It keeps its real icon, toned down so it sits in the room.
struct AppTile: View {
    let app: GuardedApp, S: CGFloat, t: Tones
    var body: some View {
        // Slightly enlarged, to crop off the rounded corners some icons come with.
        AppIcon(app: app, side: 12 * S, square: true).scaleEffect(1.14).frame(width: 12 * S, height: 12 * S).clipped()
            .saturation(0.38).colorMultiply(t[.rim])
            .padding(S).background(t[.line]).accessibilityHidden(true)
    }
}
