import AVFoundation
import SwiftUI

/*
This screen's only job is: invite the player to take a real shot right now, the step after "Tap and Shoot". Tapping the
gold frame asks Apple for the camera, then opens the same camera the home page uses; nothing is kept, like a guest. Closing the
camera, saying no to the camera, or pressing Not Now all move on to the login page.
*/
struct TryNowView: View {
    let onNext: ([Shot]) -> Void   // the shots read while trying; none after Not Now or no shot read
    let onBack: () -> Void

    @State private var turning = false
    @State private var filming = false
    @State private var shots: [Shot] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingHeader(screen: 5, onBack: onBack)
            Text("Try It Now")
                .font(Theme.display(34))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.top, 12)
            Button(action: tryIt) { viewfinder }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            Button { onNext([]) } label: {
                Text("Not Now")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $turning) {
            TurnPhoneView {
                turnSideways()
                filming = true
            }
            .fullScreenCover(isPresented: $filming, onDismiss: {
                keepUpright()
                turning = false
                onNext(shots)
            }) {
                RecordView(onSession: nil) { shots = $0 }
            }
        }
    }

    // A camera frame with gold corner brackets around the Cheddar puck; the whole frame is the button.
    private var viewfinder: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(.white.opacity(0.06))
            .overlay {
                VStack(spacing: 14) {
                    Canvas { context, size in
                        LogoPuck.logo(at: CGPoint(x: size.width / 2, y: size.height / 2), size: size.width).draw(in: context)
                    }
                    .frame(width: 220, height: 170)
                    Text("Tap to shoot")
                        .font(Theme.display(28))
                        .foregroundStyle(Theme.cheddar)
                }
            }
            .overlay { Brackets().stroke(Theme.cheddar, style: StrokeStyle(lineWidth: 4, lineCap: .round)).padding(18) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tryIt() {
        Task {
            if await AVCaptureDevice.requestAccess(for: .video) {
                turning = true
            } else {
                onNext([])
            }
        }
    }
}

// The four corner marks of a camera viewfinder.
private struct Brackets: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = min(rect.width, rect.height) * 0.14
        var path = Path()
        for (corner, dx, dy) in [(CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0),
                                 (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
                                 (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0),
                                 (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0)] {
            path.move(to: CGPoint(x: corner.x, y: corner.y + dy * arm))
            path.addLine(to: corner)
            path.addLine(to: CGPoint(x: corner.x + dx * arm, y: corner.y))
        }
        return path
    }
}

#Preview {
    TryNowView { _ in } onBack: {}
}
