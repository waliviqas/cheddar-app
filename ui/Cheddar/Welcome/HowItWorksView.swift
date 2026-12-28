import SwiftUI

/*
This screen's only job is: show how Cheddar works, the step after "Where do you shoot?". A short video plays over and
over: the phone calibrates on the net by itself, a finger taps the check and Record, the player shoots, and the phone
says the speed.
*/
struct HowItWorksView: View {
    let onNext: () -> Void
    let onBack: () -> Void
    @State private var shown = 0   // how many steps have been tapped in; one more tap after the third brings Continue
    @State private var ready = false   // Continue is showing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(screen: 4, onBack: onBack)
            Text("Tap and Shoot")
                .font(Theme.display(34))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.top, 12)
            LoopingVideo(name: "how-it-works")
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
                .padding(.horizontal, 20)
                .padding(.top, 24)
            // The three steps split the space between the video and Continue evenly, as equal cards. Each keeps its
            // card while hidden, so nothing jumps when the next one taps in.
            VStack(spacing: 12) {
                step(1, "Park your phone halfway between the net and shooting spot")
                step(2, "Wait for calibration")
                step(3, "Let it rip! Cheddar shouts your speed")
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 16)
            ZStack {
                TapHint().opacity(ready ? 0 : 1)   // gives its spot to Continue
                Button(action: onNext) {
                    Text("Continue")
                        .font(.headline)
                        .foregroundStyle(Theme.navy)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.cheddar, in: Capsule())
                }
                .scaleEffect(ready ? 1 : 0.6)
                .opacity(ready ? 1 : 0)
                .disabled(!ready)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture {
            if shown == 3 {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { ready = true }
                return
            }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { shown += 1 }
        }
        .haptic(.impact(weight: .medium), trigger: shown)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 16) {
            Text("\(number)")
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(Theme.navy)
                .frame(width: 48, height: 48)
                .background(Theme.cheddar, in: Circle())
            Text(text)
                .font(.system(size: 20, weight: .bold))   // one size for all three; the longest fits in three lines
                .foregroundStyle(.white)
                .lineLimit(3)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(shown >= number ? 1 : 0)
        .offset(y: shown >= number ? 0 : 16)
    }
}

#Preview {
    HowItWorksView {} onBack: {}
}
