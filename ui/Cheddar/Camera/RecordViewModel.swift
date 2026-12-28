import AVFoundation
import CVPipeline
import Foundation
import Observation
import SwiftUI

/*
This class's only job is: run the record screen's story — placing the net's 4 corners, filming the session while saying
each speed out loud as it's read, keeping exactly those shots after Stop without reading the video again, and handing back
the session with a slow-mo clip of each shot and a small copy of its video kept. A phone that can't read while it films
can't record. A guest's session isn't handed back or kept; after Stop the record button comes back.
*/
@MainActor
@Observable
final class RecordViewModel {
    enum Phase: Equatable {
        case tapping    // placing the net's 4 corners
        case ready      // corners set; the record button is up
        case recording
        case analyzing
        case noShots    // a Pro player's session read no shots
    }

    private(set) var phase: Phase = .tapping
    private(set) var cameraReady = false
    private(set) var taps: [CGPoint] = []  // where the player put the net's corners, in screen points
    private(set) var netLocked = false  // the dots make a real 6×4 net, so Record can come up
    private(set) var netSnapped = false  // the locked dots were snapped onto the posts, not just kept where they were placed
    private(set) var locking = false
    private(set) var calibration = CalibratingWords()  // what the record screen says while it finds the net on its own
    private var lockAttempts = 0
    private var screen = CGSize.zero
    private var bends = (left: 0.0, right: 0.0)  // how round the locked net's top corners are, in inches
    private var live: LiveSpeeds?  // says each speed while filming
    let recorder = ShotRecorder()
    private let onSession: ((Session) -> Void)?  // nil for a guest
    private let onGuestShots: (([Shot]) -> Void)?  // the onboarding's try: its shots go on to the first shot map

    init(onSession: ((Session) -> Void)?, onGuestShots: (([Shot]) -> Void)? = nil) {
        self.onSession = onSession
        self.onGuestShots = onGuestShots
    }

    // The net's outline on the screen, once all 4 corners are in: where the reader is following the net while filming,
    // otherwise the corners as placed. A locked net's rounded top corners are drawn too.
    var outline: NetOutline? {
        if phase == .recording, let followed = live?.corners, followed.count == 4 {
            let size = Vec2(screen.width, screen.height)
            return NetOutline(corners: followed.map { ScreenTaps.screenPoint(of: $0, screen: size) }, leftBend: bends.left,
                              rightBend: bends.right)
        }
        guard let ordered = ScreenTaps.ordered(taps.map { Vec2($0.x, $0.y) }) else { return nil }
        return NetOutline(corners: ordered, leftBend: netLocked ? bends.left : 0, rightBend: netLocked ? bends.right : 0)
    }

    // The net's corners in the video, once all 4 are in.
    private var corners: [Vec2]? {
        ScreenTaps.corners(taps.map { Vec2($0.x, $0.y) }, screen: Vec2(screen.width, screen.height))
    }

    // Turns the camera on, readies the voice and both net models, and starts looking for the net when the screen appears.
    func start() async {
        SpeedVoice.shared.start()
        Task.detached(priority: .utility) {
            ModelCorners.load()
            DotModelCorners.load()
        }
        calibration = CalibratingWords()
        cameraReady = await recorder.start()
        findNet()
    }

    // The size of the screen the corners are shown on, so corners found before any tap land in the right place.
    func setScreen(_ screen: CGSize) {
        self.screen = screen
    }

    // The words over the ring: what the camera sees of the net, or Calibrated once the net is locked. None while the player
    // is placing corners by hand.
    var ringWords: String? {
        if netLocked { return CalibratingWords.Words.calibrated.text }
        return taps.isEmpty ? calibration.words.text : nil
    }

    // Looks for the net about 5 times a second until it's found or the player taps. When the dot model is sure of the
    // whole net, the 4 dots land on its corners, locked.
    private func findNet() {
        guard cameraReady, phase == .tapping, taps.isEmpty else { return }
        let attempt = lockAttempts
        recorder.nextFrame { frame in
            let look = frame.map { DotModelCorners.look(in: $0) } ?? .outOfView
            Task { @MainActor [weak self] in
                guard let self, attempt == self.lockAttempts, self.phase == .tapping, self.taps.isEmpty else { return }
                guard case .found(let found) = look, self.screen != .zero else {
                    if case .found = look {} else { self.calibration.add(look) }
                    try? await Task.sleep(for: .seconds(0.2))
                    if attempt == self.lockAttempts { self.findNet() }
                    return
                }
                let screen = Vec2(self.screen.width, self.screen.height)
                self.calibration.add(look)
                self.netSnapped = true
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {  // the rings glide onto the corners
                    self.taps = found.map {
                        let point = ScreenTaps.screenPoint(of: $0, screen: screen)
                        return CGPoint(x: point.x, y: point.y)
                    }
                    self.netLocked = true
                }
            }
        }
    }

    // Adds a corner where the player tapped, up to 4, and snaps all 4 onto the net once they're in.
    func tap(_ spot: CGPoint, screen: CGSize) {
        guard phase == .tapping, taps.count < 4 else { return }
        taps.append(spot)
        self.screen = screen
        if taps.count == 4 { lockNet() }
    }

    // Moves the corner the player is dragging. The net locks again when the drag ends.
    func move(_ index: Int, to spot: CGPoint) {
        guard phase == .tapping, taps.indices.contains(index) else { return }
        taps[index] = spot
        stopLocking()
    }

    // Takes back the last corner. With none left, the camera looks for the net again.
    func undo() {
        guard phase == .tapping, !taps.isEmpty else { return }
        taps.removeLast()
        stopLocking()
        findNet()
    }

    // Unlocks the net and drops any lock still being worked out, so it can't land on dots the player has since moved.
    private func stopLocking() {
        lockAttempts += 1
        locking = false
        netLocked = false
    }

    // Moves the 4 dots onto the corners the net finder sees, snaps them onto the net in a live camera frame and checks
    // they make a real 6×4 net. If that fails, the dots as tapped get the same snap. Record waits until they lock.
    func lockNet() {
        guard phase == .tapping, let corners, let lens = PhoneLens.lens(fieldOfView: recorder.fieldOfView) else { return }
        lockAttempts += 1
        let attempt = lockAttempts, screen = Vec2(screen.width, screen.height)
        locking = true
        recorder.nextFrame { frame in
            let nudged = frame.map { ModelCorners.nudge(corners, in: $0) } ?? corners
            // Dots snapped onto the posts win, whether they started from the net finder's spots or the taps.
            let tries = [NetCorners.snap(frame, taps: nudged, lens: lens), NetCorners.snap(frame, taps: corners, lens: lens)].compactMap { $0 }
            let locked = tries.first { $0.snapped } ?? tries.first
            let shape = locked.flatMap { locked in frame.map { NetOutline.fit(corners: locked.corners, frame: $0) } }
            Task { @MainActor [weak self] in
                guard let self, attempt == self.lockAttempts else { return }
                self.locking = false
                guard let locked else {
                    self.netLocked = false
                    return
                }
                self.bends = (shape?.leftBend ?? 0, shape?.rightBend ?? 0)
                self.netSnapped = locked.snapped
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {  // the rings glide onto the corners
                    self.taps = locked.corners.map {
                        let point = ScreenTaps.screenPoint(of: $0, screen: screen)
                        return CGPoint(x: point.x, y: point.y)
                    }
                    self.netLocked = true
                }
            }
        }
    }

    // The player's check: the net is locked, so the record button comes up.
    func confirmCorners() {
        guard phase == .tapping, taps.count == 4, netLocked else { return }
        phase = .ready
    }

    // Starts filming the session, saying each speed as it's read.
    func record() {
        phase = .recording
        live = nil
        if let corners, let lens = PhoneLens.lens(fieldOfView: recorder.fieldOfView) {
            live = LiveSpeeds(corners: corners, lens: lens)
        }
        SpeedVoice.shared.startRecording()
        recorder.beginRecording(live: live) { [weak self] url in
            if let url {
                self?.analyze(url)
            } else {
                self?.reset()
            }
        }
    }

    // Stops filming; the shots said are kept once the file is sealed.
    func stopRecording() {
        live?.stop()
        SpeedVoice.shared.stopRecording()
        recorder.endRecording()
    }

    // Turns the camera off when the screen goes away.
    func stop() {
        lockAttempts += 1  // drops any look for the net still being worked out
        live?.stop()
        SpeedVoice.shared.stopRecording()
        recorder.stop()
    }

    // Keeps the shots said while filming, with a clip of each, and discards the video. Nothing reads the video again. A
    // Pro player's session is handed back, or they're told no shots were found; a guest goes straight back to the record
    // button.
    private func analyze(_ url: URL) {
        phase = .analyzing
        Task {
            let length = (try? await AVURLAsset(url: url).load(.duration).seconds) ?? 0
            let readings = live?.readings ?? []
            var shots = readings.enumerated().map { number, reading in
                Shot(id: number + 1, mph: reading.mph, square: NetGrid.square(across: reading.hit.x, up: reading.hit.y),
                     clack: reading.releaseTime)
            }
            if let onSession, !shots.isEmpty {
                let id = UUID()
                for index in shots.indices {
                    let shot = shots[index]
                    shots[index].clip = await keep("\(id)-shot\(shot.id).mov") {
                        try await ShotClip.cut(shot, from: url, length: length, to: $0)
                    }
                }
                let video = await keep("\(id).mov") { try await SessionCopy.make(from: url, to: $0) }
                try? FileManager.default.removeItem(at: url)
                onSession(Session(id: id, date: .now, shots: shots, duration: length, video: video))
            } else {
                try? FileManager.default.removeItem(at: url)
                onGuestShots?(shots)
                phase = onSession == nil ? .ready : .noShots
            }
        }
    }

    // Keeps a video made from a signed-in player's recording (a shot's clip or the session's small copy), in their
    // iCloud or on this phone. No name when it couldn't be made; the session is still logged, just without it.
    private func keep(_ name: String, making make: (URL) async throws -> Void) async -> String? {
        let file = FileManager.default.temporaryDirectory.appending(path: name)
        do {
            try await make(file)
            try await Task.detached { try SavedVideos.keep(file, as: name) }.value
            return name
        } catch {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }

    // Back to the record button with the same corners, so the player can film again.
    func reset() {
        phase = .ready
    }
}
