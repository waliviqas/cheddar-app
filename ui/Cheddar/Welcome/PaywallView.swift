import RevenueCat
import SwiftUI

/*
This screen's only job is: offer Cheddar's paid plan right after "What's Your Goal?", built around the speed they just
picked. Yearly starts with 7 free days; monthly charges right away. Yearly is picked to start. The big button buys the
picked plan through RevenueCat and moves on once "cheddar_pro" is active; Restore does the same for past purchases.
Prices come from the App Store when they load. Not Now warns that Cheddar stays a simple speed reader, then carries on with the free version. The locked Shot Map and
Sessions tabs open this same screen with a close button in place of the onboarding bar, and a general headline
("Save Every Shot") instead of their goal, since they may have set it long ago.
*/
struct PaywallView: View {
    var inOnboarding = true
    let onNext: () -> Void
    let onBack: () -> Void

    @Environment(CheddarPro.self) private var pro

    @AppStorage("speedGoal") private var goal = 0.0
    @State private var yearly = true
    @State private var shown = false
    @State private var offering: Offering?
    @State private var busy = false
    @State private var problem: String?
    @State private var askingNotNow = false

    private var package: Package? { yearly ? offering?.annual : offering?.monthly }
    private var yearlyPrice: String { offering?.annual.map { "\($0.storeProduct.localizedPriceString) a year" } ?? "$79.99 a year" }
    private var monthlyPrice: String { offering?.monthly.map { "\($0.storeProduct.localizedPriceString) a month" } ?? "$9.99 a month" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if inOnboarding {
                OnboardingHeader(screen: 8, onBack: onBack)
            } else {
                Button(action: onBack) {
                    Image(systemName: "xmark")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 6) {
                Group {
                    if inOnboarding {
                        Text("Let's Get You to ") + Text("\(Int(goal))").foregroundStyle(Theme.cheddar)
                    } else {
                        Text("Save Every Shot")
                    }
                }
                    .font(Theme.display(34))
                    .foregroundStyle(.white)
                Text("Try everything free for 7 days with yearly.")
                    .font(Theme.display(21))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            VStack(alignment: .leading, spacing: 16) {
                perk("Every shot saved, with its replay", 0)
                perk("Your shot map over time", 1)
                perk(inOnboarding ? "Track your way to \(Int(goal))" : "Track how much faster you get", 2)
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)

            Spacer(minLength: 16)

            VStack(spacing: 12) {
                plan("Yearly", price: yearlyPrice, best: true, isYearly: true)
                plan("Monthly", price: monthlyPrice, best: false, isYearly: false)
            }
            .padding(.horizontal, 20)
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
            .animation(.spring(duration: 0.5, bounce: 0.2).delay(0.35), value: shown)

            Button(action: buy) {
                Group {
                    if busy { ProgressView().tint(Theme.navy) }
                    else { Text(yearly ? "Start My 7 Days Free" : "Start Monthly") }
                }
                    .font(.headline)
                    .foregroundStyle(Theme.navy)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.cheddar, in: Capsule())
            }
            .disabled(busy)
            .padding(.horizontal, 28)
            .padding(.top, 20)

            Text(yearly ? "Free for 7 days, then \(yearlyPrice). Nothing charged today. Cancel anytime." : "\(monthlyPrice), starting today. Cancel anytime.")
                .multilineTextAlignment(.center)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

            HStack {
                Button("Not Now") { askingNotNow = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                HStack(spacing: 14) {
                    Button("Restore", action: restore).disabled(busy)
                    Button("Terms") {}
                    Button("Privacy") {}
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 28)
            .padding(.top, 14)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
        .onAppear { shown = true }
        .task { offering = try? await Purchases.shared.offerings().current }
        .alert("Not subscribing will treat Cheddar as a simple speed reader without saving any of your sessions.", isPresented: $askingNotNow) {
            Button("Cancel", role: .cancel) {}
            Button("Continue", action: onNext)
        }
        .alert("Couldn't finish", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
        .haptic(.selection, trigger: yearly)
    }

    private func buy() {
        guard let package else {
            problem = "The App Store isn't reachable right now. Check your connection and try again."
            return
        }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await Purchases.shared.purchase(package: package)
                pro.update(result.customerInfo)
                if !result.userCancelled, pro.active { onNext() }
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func restore() {
        busy = true
        Task {
            defer { busy = false }
            do {
                pro.update(try await Purchases.shared.restorePurchases())
                if pro.active { onNext() }
                else { problem = "No Cheddar Pro purchase found for this Apple account." }
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func perk(_ text: String, _ order: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.navy)
                .frame(width: 24, height: 24)
                .background(Theme.cheddar, in: Circle())
            Text(text)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
        }
        .opacity(shown ? 1 : 0)
        .offset(x: shown ? 0 : -16)
        .animation(.spring(duration: 0.5, bounce: 0.2).delay(0.1 + 0.08 * Double(order)), value: shown)
    }

    private func plan(_ title: String, price: String, best: Bool, isYearly: Bool) -> some View {
        let picked = yearly == isYearly
        return Button {
            withAnimation(.snappy(duration: 0.25)) { yearly = isYearly }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(picked ? Theme.cheddar : .white.opacity(0.35))
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                if best {
                    Text("BEST VALUE")
                        .font(.caption2.weight(.heavy))
                        .kerning(1)
                        .foregroundStyle(Theme.navy)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.cheddar, in: Capsule())
                }
                Spacer()
                Text(price)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
            .background(picked ? Theme.cheddar.opacity(0.12) : .white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(picked ? Theme.cheddar : .white.opacity(0.08), lineWidth: picked ? 2 : 1))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    PaywallView {} onBack: {}
        .environment(CheddarPro())
}
