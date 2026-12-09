import SwiftUI

/*
This view's only job is: stand in for a tab that needs Cheddar Pro, looking like the empty Sessions and Shot Map pages
but with a lock, "Subscribe to save your sessions" and a Subscribe button that opens the paywall.
*/
struct LockedView: View {
    let title: String
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                NoSessionsYet(message: "Subscribe to save your sessions", locked: true)
                Button(action: onUnlock) {
                    Text("Subscribe")
                        .font(.headline)
                        .foregroundStyle(Theme.navy)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.cheddar, in: Capsule())
                }
                .padding(.horizontal, 28)
            }
        }
        .navigationTitle(title)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

#Preview {
    NavigationStack {
        LockedView(title: "Shot Map") {}
    }
}
