import SwiftUI

/*
This view's only job is: the layout shared by the two onboarding screens that pick a speed with a slider, "Guess How
Fast You Shoot" and "What's Your Goal?". A title, sometimes a line under it, a big speed that follows the slider, and Continue.
*/
struct SpeedSliderScreen: View {
    let screen: Int
    let title: String
    var subtitle: String? = nil
    @Binding var mph: Double
    let range: ClosedRange<Double>
    let onNext: () -> Void
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(screen: screen, onBack: onBack)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(Theme.display(34))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)   // the same look as the line under the shot map's title
                        .font(Theme.display(21))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(mph))")
                    .font(Theme.display(110))
                    .foregroundStyle(Theme.cheddar)
                    .contentTransition(.numericText(value: mph))
                    .animation(.snappy(duration: 0.15), value: mph)
                Text("MPH")
                    .font(.title3.weight(.bold))
                    .kerning(1.5)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 6) {
                Slider(value: $mph, in: range, step: 1)
                    .tint(Theme.cheddar)
                HStack {
                    Text("\(Int(range.lowerBound))")
                    Spacer()
                    Text("\(Int(range.upperBound))+")
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.4))
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            Spacer()
            Button(action: onNext) {
                Text("Continue")
                    .font(.headline)
                    .foregroundStyle(Theme.navy)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.cheddar, in: Capsule())
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
        .haptic(.selection, trigger: mph)
    }
}
