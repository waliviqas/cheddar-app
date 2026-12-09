import CVPipeline
import SwiftUI

/*
This screen's only job is: show the shot map right after "Try It Now". If the player shot, their real shots from the
camera are on it; if they pressed Not Now or no shot was read, it shows the tutorial's shot, 57.3 into the middle left.
Going back and pressing Not Now keeps an earlier try's shots; a new try that reads shots replaces them.
With the tutorial's shot they tap its dot first and watch the shot as a replay, the way the app shows one.
Then a tap anywhere fills the net with months of made-up shots, so they see what the map becomes; one more tap brings Continue.
*/
struct FirstShotMapView: View {
    let shots: [Shot]   // from the try; empty means show the tutorial's shot
    let onNext: () -> Void
    let onBack: () -> Void

    @State private var filling = false   // tapped: the months of shots are coming in
    @State private var added = 0         // how many of them are on the net so far
    @State private var filled = false    // all in; the next tap brings Continue
    @State private var ready = false     // Continue is showing
    @State private var replaying: Shot?  // the tutorial shot's replay is open
    @State private var watched = false   // came back from that replay

    private static let tutorialShot = Shot(id: 1, mph: 57.3, square: .middleLeft)
    private static let monthsCount = 70

    private var base: [Shot] { shots.isEmpty ? [Self.tutorialShot] : shots }
    private var shown: [Shot] { base + Self.months(after: base.count).prefix(added) }
    private var top: Double? { shown.compactMap(\.mph).max() }
    private var dotFirst: Bool { shots.isEmpty && !watched }   // the tutorial's shot waits for its dot to be tapped

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(screen: 6, onBack: onBack)
            Text("See Where You Rip It")
                .font(Theme.display(34))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.top, 12)
            Text(filling ? "Shot after shot, your map keeps the record." : "Cheddar saves where every puck lands.")
                .font(Theme.display(21))
                .lineLimit(1)
                .minimumScaleFactor(0.8)   // the longer line stays on one row, so the map doesn't jump down
                .foregroundStyle(.white.opacity(0.75))
                .contentTransition(.opacity)
                .padding(.horizontal, 20)
                .padding(.top, 6)
            HStack(spacing: 20) {
                Stat(title: "SHOTS", value: "\(shown.count)")
                Stat(title: "TOP SPEED", value: top.mphText, highlight: true)
            }
            .contentTransition(.numericText())
            .padding(.horizontal, 20)
            .padding(.top, 16)
            MapCard(title: filling ? "AFTER A FEW MONTHS" : (shots.isEmpty ? "ONE SHOT" : "YOUR TRY")) {
                NetMapView(shots: shown, onTap: dotFirst ? { replaying = $0 } : nil)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
            ZStack {
                TapHint(text: dotFirst ? "TAP THE DOT" : "TAP ANYWHERE")
                    .contentTransition(.opacity)
                    .opacity(ready ? 0 : 1)   // gives its spot to Continue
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
        .onTapGesture(perform: fill)
        .haptic(.impact(weight: .medium), trigger: filling)
        .fullScreenCover(item: $replaying, onDismiss: { withAnimation(.easeInOut(duration: 0.3)) { watched = true } }) {
            ShotReplayView(shot: $0, session: nil, clipURL: Bundle.main.url(forResource: "tutorial-shot", withExtension: "mp4"))
        }
    }

    private func fill() {
        if filled {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { ready = true }
            return
        }
        guard !filling, !dotFirst else { return }
        withAnimation(.easeInOut(duration: 0.3)) { filling = true }
        Task {
            for _ in 0..<Self.monthsCount {
                try? await Task.sleep(for: .milliseconds(35))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { added += 1 }
            }
            filled = true
        }
    }

    // Months of made-up shots, the same every time: mostly the corners and low, like a real shooter, getting harder over the months: about 42 at the start, about 70 by the end.
    private static func months(after first: Int) -> [Shot] {
        let squares: [NetSquare] = [.topLeft, .topRight, .bottomLeft, .bottomRight, .middleLeft, .middleRight,
                                    .topLeft, .topRight, .bottomLeft, .bottomRight, .bottomMiddle, .middle, .topMiddle]
        return (0..<monthsCount).map { i in
            let r = sin(Double(i) * 91.7 + 3.1) * 43758.5453
            let mph = 42 + 28 * Double(i) / Double(monthsCount - 1) + 8 * (r - r.rounded(.down)) - 4
            return Shot(id: first + i + 1, mph: (mph * 10).rounded() / 10, square: squares[(i * 7) % squares.count])
        }
    }
}

#Preview {
    FirstShotMapView(shots: []) {} onBack: {}
}
