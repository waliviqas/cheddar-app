import SwiftUI

/*
This screen's only job is: right after the shot map, the player slides to the speed they want to hit. It starts ten
above their guess, and is saved as their goal.
*/
struct GoalView: View {
    let onNext: () -> Void
    let onBack: () -> Void

    @AppStorage("speedGuess") private var guess = 50.0
    @AppStorage("speedGoal") private var goal = 0.0   // 0 until they've picked one

    var body: some View {
        SpeedSliderScreen(screen: 7, title: "What's Your Goal?",
                          subtitle: "Pick it. We'll get you there.",
                          mph: $goal, range: 20...100, onNext: onNext, onBack: onBack)
            .onAppear { if goal == 0 { goal = min(guess + 10, 100) } }
    }
}

#Preview {
    GoalView {} onBack: {}
}
