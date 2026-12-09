import SwiftUI

extension View {
    // The simulator can't vibrate, and asking it to freezes the screen for about a third of a second, so haptics only
    // play on a real phone.
    func haptic<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
        #if targetEnvironment(simulator)
        self
        #else
        sensoryFeedback(feedback, trigger: trigger)
        #endif
    }
}
