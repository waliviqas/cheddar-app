import SwiftUI

// "TAP ANYWHERE" under an onboarding screen that moves on by tapping, in the shot map's small label style.
struct TapHint: View {
    var text = "TAP ANYWHERE"

    var body: some View {
        Label(text, systemImage: "hand.tap.fill")
            .font(.caption.weight(.bold))
            .kerning(1.5)
            .foregroundStyle(Theme.cheddar)
    }
}
