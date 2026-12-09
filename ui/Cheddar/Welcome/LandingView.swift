import SwiftUI

/*
This screen's only job is: welcome the player and send them on with Let It Rip, or to sign-in with I Have an Account.
The logo and CHEDDAR sit exactly where the opening animation leaves them, so the animation lands on this page.
*/
struct LandingView: View {
    var introPlaying = false   // the opening animation is still on top; the buttons wait for it
    let onGetStarted: () -> Void
    let onHaveAccount: () -> Void

    var body: some View {
        GeometryReader { geo in
            let logo = BrandSpot.logo(in: geo.size)
            ZStack {
                Theme.background
                Canvas { context, _ in LogoPuck.logo(at: logo, size: BrandSpot.logoSize).draw(in: context) }
                    .shadow(color: Theme.cheddar.opacity(0.25), radius: 30)
                Text("CHEDDAR")
                    .font(Theme.display(56))
                    .foregroundStyle(.white)
                    .position(x: logo.x, y: logo.y + BrandSpot.nameBelowLogo)
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            VStack(spacing: 12) {
                Button(action: onGetStarted) {
                    Text("Let It Rip")
                        .font(.headline)
                        .foregroundStyle(Theme.navy)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.cheddar, in: Capsule())
                }
                Button(action: onHaveAccount) {
                    Text("I Have an Account")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .opacity(introPlaying ? 0 : 1)
            .animation(.easeOut(duration: 0.45), value: introPlaying)
        }
    }
}

#Preview {
    LandingView {} onHaveAccount: {}
}
