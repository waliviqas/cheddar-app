import SwiftUI

/*
This screen's only job is: ask where the player shoots, the first step after Let It Rip. A tap shoots a puck into
that spot's net and saves the answer; once it scores, Continue pops up. Tapping another spot changes the answer.
*/
struct WhereView: View {
    let onPicked: () -> Void
    let onBack: () -> Void

    @AppStorage("shootingSpot") private var saved = ""
    @State private var picked: Spot?
    @State private var shotAt = Date.now
    @State private var scored = false   // flips each time a puck reaches the net
    @State private var ready = false   // Continue is showing
    @State private var shown = false   // the tiles have popped in

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(screen: 2, onBack: onBack)
            VStack(alignment: .leading, spacing: 6) {
                Text("Where do you shoot?")
                    .font(Theme.display(34))
                    .foregroundStyle(.white)
                Text("We'll set Cheddar up for your spot.")
                    .font(Theme.display(21))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            VStack(spacing: 12) {
                HStack(spacing: 12) { tile(.driveway, 0); tile(.garage, 1) }
                HStack(spacing: 12) { tile(.basement, 2); tile(.rink, 3) }
            }
            .frame(maxHeight: 560)   // keeps the tiles about one and a half times as tall as wide on big phones
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 16)
            Button(action: onPicked) {
                Text("Continue")
                    .font(.headline)
                    .foregroundStyle(Theme.navy)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.cheddar, in: Capsule())
            }
            .scaleEffect(ready ? 1 : 0.6)
            .opacity(ready ? 1 : 0)
            .disabled(!ready)
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
        .onAppear { shown = true }
        .haptic(.impact(weight: .light), trigger: picked)   // the stick on the puck
        .haptic(.impact(weight: .heavy), trigger: scored)   // the puck in the net
    }

    private func tile(_ spot: Spot, _ order: Int) -> some View {
        let isPicked = picked == spot
        return Button { pick(spot) } label: {
            VStack(spacing: 18) {
                TimelineView(.animation(paused: !isPicked)) { timeline in
                    SpotDrawing(spot: spot, clock: isPicked ? timeline.date.timeIntervalSince(shotAt) : nil)
                }
                .aspectRatio(130.0 / 80.0, contentMode: .fit)
                .frame(maxWidth: 156)
                Text(spot.rawValue)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isPicked ? Theme.cheddar.opacity(0.12) : .white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isPicked ? Theme.cheddar : .white.opacity(0.08), lineWidth: isPicked ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if isPicked {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.navy)
                        .frame(width: 24, height: 24)
                        .background(Theme.cheddar, in: Circle())
                        .padding(10)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
        }
        .buttonStyle(.plain)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 24)
        .animation(.spring(duration: 0.5, bounce: 0.2).delay(0.06 + 0.07 * Double(order)), value: shown)
    }

    private func pick(_ spot: Spot) {
        guard picked != spot else { return }
        saved = spot.rawValue
        shotAt = .now
        withAnimation(.snappy(duration: 0.25)) { picked = spot }
        Task {
            try? await Task.sleep(for: .seconds(SpotDrawing.flight))
            scored.toggle()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { ready = true }
        }
    }
}

enum Spot: String, CaseIterable {
    case driveway = "Driveway", garage = "Garage", basement = "Basement", rink = "Rink"
}

// A line picture of each spot, drawn in a 130 by 80 point box scaled to fit, with the ground at the bottom and
// Cheddar's red net in every one. The net keeps a real net's shape: half again as wide as it is tall. Once the spot
// is picked, clock counts the seconds: the puck flies into the net, the net jolts and lights up, the puck drops.
private struct SpotDrawing: View {
    static let flight = 0.26   // seconds from the stick to the net

    let spot: Spot
    let clock: Double?

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 130, size.height / 80)
            context.translateBy(x: (size.width - 130 * scale) / 2, y: (size.height - 80 * scale) / 2)
            context.scaleBy(x: scale, y: scale)

            let style = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
            func line(_ points: [CGPoint], faint: Bool = false) {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(.white.opacity(faint ? 0.35 : 0.85)), style: style)
            }
            func across(_ y: CGFloat, from x0: CGFloat = 2, to x1: CGFloat = 128, faint: Bool = false) {
                line([CGPoint(x: x0, y: y), CGPoint(x: x1, y: y)], faint: faint)
            }

            across(78)
            switch spot {
            case .driveway:
                line([CGPoint(x: 10, y: 78), CGPoint(x: 10, y: 42), CGPoint(x: 42, y: 16),
                      CGPoint(x: 74, y: 42), CGPoint(x: 74, y: 78)])
                line([CGPoint(x: 22, y: 78), CGPoint(x: 22, y: 54), CGPoint(x: 62, y: 54), CGPoint(x: 62, y: 78)])
                across(61, from: 22, to: 62, faint: true)
                across(68, from: 22, to: 62, faint: true)
            case .garage:
                for y in stride(from: 20, through: 68, by: 12) { across(CGFloat(y), from: 18, to: 112, faint: true) }
                line([CGPoint(x: 18, y: 78), CGPoint(x: 18, y: 8), CGPoint(x: 112, y: 8), CGPoint(x: 112, y: 78)])
            case .basement:
                across(10)
                across(18, faint: true)
                line([CGPoint(x: 12, y: 78), CGPoint(x: 12, y: 66), CGPoint(x: 26, y: 66), CGPoint(x: 26, y: 54),
                      CGPoint(x: 40, y: 54), CGPoint(x: 40, y: 42), CGPoint(x: 54, y: 42)])
            case .rink:
                across(16, faint: true)
                for x in [24, 65, 106] {
                    line([CGPoint(x: CGFloat(x), y: 16), CGPoint(x: CGFloat(x), y: 46)], faint: true)
                }
                across(46)
                across(70, faint: true)
            }

            let goal = self.goal
            func puck(at clock: Double) {
                let t = CGFloat(min(clock / Self.flight, 1))   // 0 on the stick, 1 in the net
                let start = CGPoint(x: 4, y: 71)
                let hit = CGPoint(x: goal.midX + goal.width * 0.15, y: goal.minY + goal.height * 0.4)
                let size = 1 - 0.3 * t   // smaller as it flies away
                let w = 11 * size, h = 6 * size
                let x = start.x + (hit.x - start.x) * t
                var y = start.y + (hit.y - start.y) * t * t   // stays low, then rises
                if t == 1 {   // drops to the bottom of the net
                    let fall = CGFloat(min((clock - Self.flight) / 0.18, 1))
                    y = hit.y + (78 - 1.25 - h / 2 - hit.y) * fall * fall
                } else {
                    for (dy, length) in [(-2.2, 0.6), (0, 1), (2.2, 0.5)] as [(CGFloat, CGFloat)] {
                        let tail = x - w / 2 - 2
                        var streak = Path()
                        streak.move(to: CGPoint(x: tail, y: y + dy * size))
                        streak.addLine(to: CGPoint(x: tail - 16 * length * min(t * 4, 1), y: y + dy * size))
                        context.stroke(streak, with: .color(Theme.ice.opacity(0.8)),
                                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    }
                }
                let body = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                let side = Path(roundedRect: body, cornerRadius: h * 0.4)
                context.fill(side, with: .color(Theme.cheddar))
                context.fill(side, with: .color(.black.opacity(0.3)))
                context.fill(Path(ellipseIn: CGRect(x: body.minX, y: body.minY, width: w, height: h * 0.6)),
                             with: .color(Theme.cheddar))
            }

            let since = clock.map { $0 - Self.flight } ?? -1   // seconds since the puck hit the net
            var net = Self.frame(goal)
            if since > 0 {
                let jolt = 1 + 0.08 * exp(-since * 9) * sin(since * 40)
                net = net.applying(CGAffineTransform(translationX: goal.midX, y: goal.maxY)
                    .scaledBy(x: jolt, y: jolt)
                    .translatedBy(x: -goal.midX, y: -goal.maxY))
            }
            let light = since > 0 ? max(0, 1 - since / 0.4) : 0   // the goal light
            if light > 0 {
                var inside = net
                inside.closeSubpath()
                context.fill(inside, with: .color(Theme.goalRed.opacity(0.22 * light)))
            }
            if let clock { puck(at: clock) }
            if light > 0 {   // a glow from wide, faint strokes; a blur here froze the first goal for half a second
                for (width, strength) in [(11, 0.12), (8, 0.2), (5.5, 0.35)] as [(CGFloat, Double)] {
                    context.stroke(net, with: .color(Theme.goalRed.opacity(strength * light)),
                                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                }
            }
            context.stroke(net, with: .color(Theme.goalRed), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    private var goal: CGRect {
        func net(_ x: CGFloat, _ width: CGFloat) -> CGRect {
            CGRect(x: x, y: 78 - width / 1.5, width: width, height: width / 1.5)
        }
        switch spot {
        case .driveway: return net(86, 36)
        case .garage, .rink: return net(44, 42)
        case .basement: return net(72, 42)
        }
    }

    private static func frame(_ goal: CGRect) -> Path {
        let r: CGFloat = 6
        var path = Path()
        path.move(to: CGPoint(x: goal.minX, y: goal.maxY))
        path.addLine(to: CGPoint(x: goal.minX, y: goal.minY + r))
        path.addQuadCurve(to: CGPoint(x: goal.minX + r, y: goal.minY), control: CGPoint(x: goal.minX, y: goal.minY))
        path.addLine(to: CGPoint(x: goal.maxX - r, y: goal.minY))
        path.addQuadCurve(to: CGPoint(x: goal.maxX, y: goal.minY + r), control: CGPoint(x: goal.maxX, y: goal.minY))
        path.addLine(to: CGPoint(x: goal.maxX, y: goal.maxY))
        return path
    }
}

#Preview {
    WhereView {} onBack: {}
}
