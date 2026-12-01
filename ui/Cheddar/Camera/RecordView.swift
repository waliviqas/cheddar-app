import SwiftUI

/*
This screen's only job is: show the camera, let the player set the net's 4 corners (tap, drag, undo, then the check),
draw the net's grid on them, film the session, and show the result. A signed-in player's session goes back to the
screen that opened this one; a guest sees each shot's speed here, and anyone with no shots read sees that none were found.
*/
struct RecordView: View {
    @State private var model: RecordViewModel
    @State private var dragFrom: (finger: CGPoint, dot: CGPoint)?  // where the finger went down, and where its corner was then
    @GestureState private var dragged: Int?  // the corner under the finger, so its ring shows a crosshair; clears itself when the drag ends or is cut off
    @State private var askingHeight = false
    @State private var heightText = ""  // what the player is typing for the phone's height, in inches
    @Environment(\.dismiss) private var dismiss

    private static let screen = "screen"

    init(onSession: ((Session) -> Void)?) {
        _model = State(initialValue: RecordViewModel(onSession: onSession))
    }

    var body: some View {
        ZStack {
            CameraPreview(session: model.recorder.session)
                .ignoresSafeArea()
            netLayer
            controls
        }
        .overlay(alignment: .topLeading) {
            closeButton
                .padding(16)
        }
        .overlay(alignment: .top) {
            if model.phase == .tapping {
                VStack(spacing: 8) {
                    Text(cornerHint)
                        .font(.footnote)
                        .padding(8)
                        .background(.ultraThinMaterial, in: Capsule())
                    Text("Whole net and your shooting spot in view")
                        .font(.footnote)
                        .padding(8)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(16)
                .allowsHitTesting(false)
            }
        }
        .alert("How high is your phone?", isPresented: $askingHeight) {
            TextField("Inches", text: $heightText)
                .keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            if model.lensHeight != nil {
                Button("Don't use a height", role: .destructive) { model.setLensHeight(nil) }
            }
            Button("Save") {
                if let inches = Double(heightText.replacingOccurrences(of: ",", with: ".")) { model.setLensHeight(inches) }
            }
        } message: {
            Text("Measure in inches from the ground your net sits on, straight up to the middle of the camera lens.")
        }
        .task {
            UIApplication.shared.isIdleTimerDisabled = true  // nobody touches a phone on a tripod, so it would lock mid-session
            await model.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.stop()
        }
    }

    // What the player does next while setting the net.
    private var cornerHint: String {
        if model.taps.count < 4 { return "Tap the 4 corners of the net · \(model.taps.count) of 4" }
        if model.locking { return "Finding the net…" }
        if model.netLocked {
            return model.netSnapped ? "Locked on the net · tap the check" : "Couldn't find the posts · drag the dots onto their inside corners"
        }
        return "Drag the red dots onto the inside corners of the posts"
    }

    // Picks which control to show for the moment the screen is in.
    @ViewBuilder
    private var controls: some View {
        switch model.phase {
        case .tapping:
            cornerButtons
        case .ready:
            recordButton
        case .recording:
            stopButton
        case .analyzing:
            ProgressView("Saving your shots…")
                .padding(24)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        case .result(let speeds):
            ResultView(speeds: speeds) { model.reset() }
        }
    }

    // The net's corners over the camera picture: tap to add one, drag one to move it. Once they're set, the net's grid
    // is drawn on them. It covers the whole screen, like the picture, so a spot here lines up with the video.
    private var netLayer: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .named(Self.screen)) { spot in model.tap(spot, screen: geometry.size) }
                if model.phase != .tapping || model.netLocked {
                    // While filming, the grid is drawn again at every screen refresh, following the net.
                    TimelineView(.animation(paused: model.phase != .recording)) { _ in
                        if let outline = model.outline { NetGridOverlay(outline: outline) }
                    }
                }
                ForEach(model.taps.indices, id: \.self) { index in
                    CornerRing(color: model.taps.count == 4 && !model.netLocked && !model.locking ? Theme.goalRed : Theme.cheddar,
                               dragging: dragged == index, locked: model.netLocked)
                        .frame(width: 56, height: 56)  // easier to grab than the ring itself
                        .contentShape(Rectangle())
                        .gesture(drag(index))
                        .position(model.taps[index])
                }
            }
            .coordinateSpace(.named(Self.screen))
        }
        .ignoresSafeArea()
        .onChange(of: dragged) { before, now in
            if before != nil && now == nil { model.lockNet() }  // the finger lifted, or the drag was cut off
        }
    }

    // Moves a corner with the finger without jumping it under the finger's middle. Each new touch starts from where its own
    // corner is now, even when the last drag was cut off before the finger lifted.
    private func drag(_ index: Int) -> some Gesture {
        DragGesture(coordinateSpace: .named(Self.screen))
            .updating($dragged) { _, corner, _ in corner = index }
            .onChanged { drag in
                if dragFrom?.finger != drag.startLocation { dragFrom = (drag.startLocation, model.taps[index]) }
                guard let from = dragFrom?.dot else { return }
                model.move(index, to: CGPoint(x: from.x + drag.translation.width, y: from.y + drag.translation.height))
            }
            .onEnded { _ in dragFrom = nil }
    }

    // Undo takes back the last corner; the check, once all 4 are in, sets them and brings up the record button.
    private var cornerButtons: some View {
        VStack {
            Spacer()
            if !model.cameraReady {
                cameraUnavailable
            }
            HStack(spacing: 24) {
                if !model.taps.isEmpty {
                    Button { model.undo() } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Undo")
                }
                if model.taps.count == 4 {
                    Button { model.confirmCorners() } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(Theme.navy)
                            .frame(width: 76, height: 76)
                            .background(Theme.cheddar, in: Circle())
                    }
                    .disabled(!model.netLocked)
                    .opacity(model.netLocked ? 1 : 0.4)
                    .accessibilityLabel("Done")
                }
            }
            .padding(.bottom, 32)
        }
    }

    // The big red circle that starts filming the session, with the phone's height above it. A phone that can't read while
    // it films gets a note instead, since nothing is read after Stop.
    private var recordButton: some View {
        VStack {
            Spacer()
            if !model.cameraReady {
                cameraUnavailable
            } else if !model.recorder.handsOverFrames {
                cantReadWhileFilming
            } else {
                heightButton
            }
            Button {
                model.record()
            } label: {
                Circle()
                    .fill(.red)
                    .frame(width: 72, height: 72)
                    .overlay(Circle().stroke(.white, lineWidth: 4).padding(-8))
            }
            .disabled(!model.cameraReady || !model.recorder.handsOverFrames)
            .padding(.bottom, 32)
        }
    }

    // The phone's measured height, or a nudge to add it. Tapping it asks for the number.
    private var heightButton: some View {
        Button {
            heightText = model.lensHeight.map { String(format: "%g", $0) } ?? ""
            askingHeight = true
        } label: {
            Text(model.lensHeight.map { "Phone height \(String(format: "%g", $0)) inches · Change" } ?? "Add your phone's height")
                .font(.footnote)
                .foregroundStyle(.primary)
                .padding(8)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.bottom, 8)
    }

    private var cantReadWhileFilming: some View {
        Text("This iPhone can't clock shots while it films")
            .font(.footnote)
            .padding(8)
            .background(.ultraThinMaterial, in: Capsule())
    }

    private var cameraUnavailable: some View {
        Text("Camera unavailable — Cheddar needs a real iPhone with camera access")
            .font(.footnote)
            .padding(8)
            .background(.ultraThinMaterial, in: Capsule())
    }

    // Same close button as the shot replay.
    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
        }
    }

    // The square that stops filming and keeps the shots said.
    private var stopButton: some View {
        VStack {
            Spacer()
            Button {
                model.stopRecording()
            } label: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.red)
                    .frame(width: 56, height: 56)
                    .overlay(Circle().stroke(.white, lineWidth: 4).padding(-16))
            }
            .padding(.bottom, 32)
        }
    }
}

#Preview {
    RecordView { _ in }
}
