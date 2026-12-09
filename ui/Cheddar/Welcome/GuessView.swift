import SwiftUI

/*
This screen's only job is: right after "Where do you shoot?", the player slides to how fast they think they shoot.
The guess is saved so Cheddar can show it next to their real speed later.
*/
struct GuessView: View {
    let onNext: () -> Void
    let onBack: () -> Void

    @AppStorage("speedGuess") private var guess = 50.0

    var body: some View {
        SpeedSliderScreen(screen: 3, title: "Guess How Fast You Shoot", mph: $guess, range: 20...100, onNext: onNext, onBack: onBack)
    }
}

#Preview {
    GuessView {} onBack: {}
}
