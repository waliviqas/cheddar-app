import SwiftUI

/*
This file's only job is: pick the first screen. Until the player signs in with Apple or Google or continues as a
guest, every time the app opens: the opening animation, then Let It Rip, then "Where do you shoot?" once they press
it, then "Guess How Fast You Shoot", then "Tap and Shoot", then "Try It Now", then the shot map (their try, or
the tutorial's shot), then "What's Your Goal?", then the paywall. Paying or Not Now both go straight to the home page,
and the onboarding is never shown again. Paying first asks "What should we call you?". Cheddar Pro unlocks the Shot
Map and Sessions tabs; without it they're locked.
I Have an Account goes straight to the login page with only Apple and Google, no guest option, then "What should we
call you?" if they have no name yet, then the home page.
Deleting the account goes back to Let It Rip.
Once they're in, the opening animation only plays when they come back from more than three hours away. Over Let It
Rip it lands on the same logo, so it just swaps over and only the button fades in; over the home page it fades away.
*/
struct AppFlow: View {
    @AppStorage("lastLeft") private var lastLeft = 0.0  // when the player last left the app, seconds since 1970
    @State private var guest = false   // continued as a guest, until the app closes
    @Environment(\.scenePhase) private var scenePhase
    @State private var signedIn = supabase.auth.currentSession != nil
    @State private var player = PlayerName()
    @State private var intro: Bool
    @State private var leftApp = false
    @State private var pressedLetItRip = false   // since the app opened or the animation last played
    @State private var hasAccount = false   // pressed I Have an Account, same timing as pressedLetItRip
    @State private var pickedSpot = false   // answered "Where do you shoot?", same timing as pressedLetItRip
    @State private var guessed = false   // went past "Guess How Fast You Shoot", same timing as pressedLetItRip
    @State private var sawHowItWorks = false   // went past "Tap and Shoot", same timing as pressedLetItRip
    @State private var sawTryNow = false   // went past "Try It Now", same timing as pressedLetItRip
    @State private var triedShots: [Shot] = []   // read during "Try It Now"; none shows the tutorial's shot
    @State private var sawShotMap = false   // went past the first shot map, same timing as pressedLetItRip
    @State private var setGoal = false   // went past "What's Your Goal?", same timing as pressedLetItRip
    @AppStorage("onboarded") private var onboarded = false   // went past the paywall once, paid or not
    @State private var pro = CheddarPro()

    private static let awayForIntro: TimeInterval = 3 * 60 * 60

    private var loggedIn: Bool { signedIn || guest || onboarded }   // past the welcome screens

    // Decided before the first frame, so the page underneath never flashes before the animation.
    init() {
        let defaults = UserDefaults.standard
        let loggedIn = supabase.auth.currentSession != nil || defaults.bool(forKey: "onboarded")
        let away = Date().timeIntervalSince1970 - defaults.double(forKey: "lastLeft")
        _intro = State(initialValue: !loggedIn || away > Self.awayForIntro)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()   // behind every page, so a fade between two pages never dims
            if !loggedIn && !pressedLetItRip && !hasAccount {
                LandingView(introPlaying: intro) {
                    withAnimation(.easeInOut(duration: 0.3)) { pressedLetItRip = true }
                } onHaveAccount: {
                    hasAccount = true
                }
            } else if !loggedIn && pressedLetItRip && !pickedSpot {
                WhereView {
                    withAnimation(.easeInOut(duration: 0.3)) { pickedSpot = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { pressedLetItRip = false }
                }
            } else if !loggedIn && pressedLetItRip && !guessed {
                GuessView {
                    withAnimation(.easeInOut(duration: 0.3)) { guessed = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { pickedSpot = false }
                }
            } else if !loggedIn && pressedLetItRip && !sawHowItWorks {
                HowItWorksView {
                    withAnimation(.easeInOut(duration: 0.3)) { sawHowItWorks = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { guessed = false }
                }
            } else if !loggedIn && pressedLetItRip && !sawTryNow {
                TryNowView { shots in
                    if !shots.isEmpty { triedShots = shots }   // Not Now after an earlier try keeps that try
                    withAnimation(.easeInOut(duration: 0.3)) { sawTryNow = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { sawHowItWorks = false }
                }
            } else if !loggedIn && pressedLetItRip && !sawShotMap {
                FirstShotMapView(shots: triedShots) {
                    withAnimation(.easeInOut(duration: 0.3)) { sawShotMap = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { sawTryNow = false }
                }
            } else if !loggedIn && pressedLetItRip && !setGoal {
                GoalView {
                    withAnimation(.easeInOut(duration: 0.3)) { setGoal = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { sawShotMap = false }
                }
            } else if !loggedIn && pressedLetItRip {
                PaywallView {
                    withAnimation(.easeInOut(duration: 0.3)) { onboarded = true }
                } onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { setGoal = false }
                }
            } else if !loggedIn {
                LoginView(introPlaying: intro, showsGuest: !hasAccount, returning: hasAccount, onBack: {
                    withAnimation(.easeInOut(duration: 0.3)) { hasAccount = false }
                }) {
                    signedIn = true
                    player.reload()
                } onGuest: {
                    guest = true
                    player.forget()
                }
            } else if signedIn || pro.active, player.name == nil {
                NameView()
            } else {
                HomeView(guest: !signedIn) {
                    signedIn = false
                    guest = false
                    onboarded = false
                    pressedLetItRip = false
                    hasAccount = false
                    pickedSpot = false
                    guessed = false
                    sawHowItWorks = false
                    sawTryNow = false
                    sawShotMap = false
                    setGoal = false
                    triedShots = []
                    player.forget()
                }
            }
            if intro {
                IntroView(onFinish: finishIntro)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .environment(player)
        .environment(pro)
        .task { await pro.follow() }
        .onAppear { lastLeft = Date().timeIntervalSince1970 }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                lastLeft = Date().timeIntervalSince1970
                leftApp = true
            }
            // Only after really leaving the app: the Apple sign-in sheet or Face ID also blink the app inactive.
            if phase == .active, leftApp {
                leftApp = false
                arrive()
            }
        }
    }

    private func arrive() {
        let now = Date().timeIntervalSince1970
        if !loggedIn {
            pressedLetItRip = false   // the animation lands on Let It Rip again
            hasAccount = false
            pickedSpot = false
            guessed = false
            sawHowItWorks = false
            sawTryNow = false
            sawShotMap = false
            setGoal = false
            triedShots = []
            intro = true
        } else if now - lastLeft > Self.awayForIntro {
            intro = true
        }
        lastLeft = now
    }

    private func finishIntro() {
        if loggedIn {
            withAnimation(.easeOut(duration: 0.35)) { intro = false }
        } else {
            intro = false
        }
    }
}
