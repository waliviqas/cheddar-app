import SwiftUI

/*
This screen's only job is: the home page and its tab bar, so the player can switch between Home, Shot Map, Sessions
and Settings. A gold Start Session bar at the top of Home opens the turn-your-phone screen, which opens the camera,
sideways. The picked tab is white, so gold means only Start.
Without Cheddar Pro a player gets only the speed reader: Shot Map and Sessions show a lock and a button that opens the
paywall. Closing the camera comes back here; a Cheddar Pro player's finished recording is logged as a session and
opens on the Sessions tab. The top of Home greets the player by name, and stats sit under Start Session
(locked without Cheddar Pro).
*/
enum Route: Hashable {
    case session(Session.ID)
}

struct HomeView: View {
    var guest = false                 // no account
    var onSignedOut: () -> Void = {}

    @Environment(PlayerName.self) private var player
    @Environment(CheddarPro.self) private var pro
    @State private var paywall = false
    @State private var store = SessionStore()
    @State private var sessionsPath: [Route] = []
    @State private var turning = false
    @State private var filming = false
    @State private var tab = Tab.home

    private enum Tab { case home, shotMap, sessions, settings }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 14) {
                        StartSessionButton { turning = true }
                        HomeStats(locked: !pro.active) { paywall = true }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .background(Theme.background.ignoresSafeArea())
                .navigationTitle(player.name.map { "Welcome, \($0)" } ?? "Home")
            }
            .tint(Theme.cheddar)
            .tabItem { Label("Home", systemImage: "house.fill") }
            .tag(Tab.home)

            NavigationStack {
                if !pro.active {
                    LockedView(title: "Shot Map") { paywall = true }
                } else {
                    ShotMapView()
                }
            }
            .tint(Theme.cheddar)
            .tabItem { Label("Shot Map", image: "ShotMapTab") }
            .tag(Tab.shotMap)

            NavigationStack(path: $sessionsPath) {
                if !pro.active {
                    LockedView(title: "Sessions") { paywall = true }
                } else {
                    SessionsView()
                        .navigationDestination(for: Route.self) { route in
                            switch route {
                            case .session(let id):
                                if let session = store.session(id) {
                                    SessionDetailView(session: session)
                                }
                            }
                        }
                }
            }
            .tint(Theme.cheddar)
            .tabItem { Label("Sessions", systemImage: "play.rectangle.on.rectangle.fill") }
            .tag(Tab.sessions)

            NavigationStack {
                SettingsView(guest: guest, onAccountDeleted: onSignedOut)
            }
            .tint(Theme.cheddar)
            .tabItem { Label("Settings", systemImage: "gearshape.fill") }
            .tag(Tab.settings)
        }
        .environment(store)
        .environment(\.speedRange, store.speedRange)
        .tint(.white)
        .onAppear { store.load() }
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(inOnboarding: false) { paywall = false } onBack: { paywall = false }
                .environment(pro)
        }
        .fullScreenCover(isPresented: $turning) {
            TurnPhoneView {
                turnSideways()
                filming = true
            }
            .fullScreenCover(isPresented: $filming, onDismiss: {
                keepUpright()
                turning = false
            }) {
                RecordView(onSession: keepSession)
            }
        }
    }

    // A Cheddar Pro player's session is logged and opens on the Sessions tab. Anyone else's isn't kept: the camera goes
    // back to the record button.
    private var keepSession: ((Session) -> Void)? {
        guard pro.active else { return nil }
        return { session in
            store.log(session)
            sessionsPath = [.session(session.id)]
            tab = .sessions
            filming = false
        }
    }
}

#Preview {
    HomeView()
        .environment(PlayerName())
        .environment(CheddarPro())
}

// The Start Session bar at the top of Home, styled exactly like the picked plan on the paywall.
struct StartSessionButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "record.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.cheddar)
                Text("Start Session")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
            .background(Theme.cheddar.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.cheddar, lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
