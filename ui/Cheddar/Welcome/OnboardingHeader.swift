import SwiftUI

/*
This view's only job is: the top row of every onboarding screen. A back arrow, and a gold bar that grows a little on
each screen so the player can see the end coming.
*/
struct OnboardingHeader: View {
    static let screens = 8   // Let It Rip is 1, the paywall is 8 and last; Home comes after it
    let screen: Int
    let onBack: () -> Void

    @State private var grown = false   // starts at the last screen's length, then grows to this one's

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            GeometryReader { bar in
                Capsule()
                    .fill(.white.opacity(0.12))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Theme.cheddar)
                            .frame(width: bar.size.width * CGFloat(grown ? screen : screen - 1) / CGFloat(Self.screens))
                    }
            }
            .frame(height: 4)
        }
        .padding(.leading, 12)
        .padding(.trailing, 20)
        .onAppear {
            withAnimation(.spring(duration: 0.6, bounce: 0.2).delay(0.25)) { grown = true }
        }
    }
}

#Preview {
    OnboardingHeader(screen: 2) {}
        .background(Theme.background)
}
