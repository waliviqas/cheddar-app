import GoogleSignIn
import RevenueCat
import SwiftUI

/*
This file's only job is: boot the app and show the first screen.
*/
@main
struct CheddarApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // RevenueCat's public key for the App Store app. Public by design: it ships inside the app.
        Purchases.configure(withAPIKey: "appl_MusVxPwygPjwQXaCCYQLzUToUeO")
        Task.detached(priority: .utility) {  // so the record screen can find the net at once
            ModelCorners.load()
            DotModelCorners.load()
        }
    }

    var body: some Scene {
        WindowGroup {
            AppFlow()
                .preferredColorScheme(.dark)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }  // Google's sign-in hands back here
                .task { await SavedVideos.findCloud() }
        }
    }
}
