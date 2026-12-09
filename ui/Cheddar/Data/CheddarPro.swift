import Foundation
import Observation
import RevenueCat

/*
This class's only job is: know whether the player has Cheddar Pro, the paid plan. It remembers the last answer so the
app opens unlocked without waiting for the internet, then follows RevenueCat for changes: a purchase, a restore, or a
subscription running out.
*/
@MainActor
@Observable
final class CheddarPro {
    private(set) var active = UserDefaults.standard.bool(forKey: "cheddarPro")

    func update(_ info: CustomerInfo) {
        active = info.entitlements["cheddar_pro"]?.isActive == true
        UserDefaults.standard.set(active, forKey: "cheddarPro")
    }

    func follow() async {
        for await info in Purchases.shared.customerInfoStream { update(info) }
    }
}
