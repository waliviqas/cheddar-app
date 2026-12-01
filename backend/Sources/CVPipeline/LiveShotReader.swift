import CoreVideo

/*
This class's only job is: take each camera frame as it arrives and hand back the speeds that are safe to say right now.

FastFramesBack finds the spots and ShotLogic reads the shots. The camera says when a frame never arrived, and those losses go
to ShotLogic, which holds back any shot they could have changed.
*/
struct LiveShotReader {
    private var finder: FastFramesBack
    private var logic: ShotLogic
    private var lastFrame = -Double.infinity
    private var lostSinceLast = 0
    private var tracker: NetTracker?
    private var lens: Lens?
    private var height: Double?  // the phone lens's measured height, in inches, when the player gave it
    private var followed: [(time: Double, corners: [Vec2])] = []  // the net's corners in each recent frame
    private(set) var corners: [Vec2] = []  // the net's corners in the newest frame

    init(lane: (rows: Range<Int>, columns: Range<Int>), pose: CameraPose, scale: Double, readsLater: Bool = false) {
        finder = FastFramesBack(rows: lane.rows, columns: lane.columns, scale: scale)
        logic = ShotLogic(pose: pose, scale: scale, laneX: Double(lane.columns.lowerBound)...Double(lane.columns.upperBound),
                          readsLater: readsLater)
    }

    // Starts on the first frame from the corners the player locked, without snapping them again, and follows the net from
    // there. Places the phone, at the measured height when there is one, and picks the strip to search, unless a strip is
    // given. No answer means the corners can't be a net. readsLater: decided shots are handed back by takeDecided for `fitter`.
    init?(firstFrame: CVPixelBuffer, corners: [Vec2], lens: Lens, height: Double? = nil, readsLater: Bool = false,
          lane: (rows: Range<Int>, columns: Range<Int>)? = nil) {
        guard let pose = CameraPose(corners: corners, lens: lens, height: height) else { return nil }
        self.init(lane: lane ?? ShotReader.lane(corners: corners, pose: pose), pose: pose, scale: ShotReader.netScale(corners),
                  readsLater: readsLater)
        CVPixelBufferLockBaseAddress(firstFrame, .readOnly)
        tracker = Plane(frame: firstFrame).map { NetTracker(start: $0, corners: corners) }
        CVPixelBufferUnlockBaseAddress(firstFrame, .readOnly)
        self.corners = corners
        self.lens = lens
        self.height = height
    }

    var fitter: ShotLogic.Fitter { logic.fitter }

    // The shots decided since the last call, when reading later. Each is measured from where the net sat when the puck was
    // first seen, before the shot could hit it, at the measured height when there is one.
    mutating func takeDecided() -> [ShotLogic.Decided] {
        logic.takeDecided().map { shot in
            var shot = shot
            if let lens, let seen = shot.flight.first?.t, let then = followed.last(where: { $0.time <= seen }) {
                shot.pose = CameraPose(corners: then.corners, lens: lens, height: height)
            }
            return shot
        }
    }

    // Every shot so far, said out loud or held back, for checking against the whole-video reader in tests.
    var notes: [ShotLogic.Note] { logic.notes }

    // Call when the camera drops a frame, or whenever a frame never reaches feed.
    mutating func noteDropped(_ count: Int = 1) {
        lostSinceLast += count
    }

    // One full-size camera frame, 420 or red-green-blue. Gives the speeds that are safe to say now.
    mutating func feed(_ frame: CVPixelBuffer, time: Double) -> [ShotReading] {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        let spots = finder.add(frame, time: time)
        if let picture = Plane(frame: frame), let found = tracker?.step(picture) {
            corners = found
            followed.append((time, found))
            if followed.count > 1_440 { followed.removeFirst(720) }  // keeps at least 3 s, as long as a shot stays undecided
        }
        CVPixelBufferUnlockBaseAddress(frame, .readOnly)
        return step(spots, time)
    }

    // The same, with the strip's darkness already made by FastFramesBack.storeDarkness.
    mutating func feed(darkness: UnsafePointer<UInt8>, time: Double) -> [ShotReading] {
        step(finder.add(darkness: darkness, time: time), time)
    }

    private mutating func step(_ spots: SpotFrame?, _ time: Double) -> [ShotReading] {
        if lostSinceLast > 0 {
            logic.noteGap(from: lastFrame, to: time, lost: lostSinceLast)
            lostSinceLast = 0
        }
        lastFrame = time
        guard let spots else { return [] }
        let before = logic.notes.count
        logic.feed(spots, frameTime: time)
        return logic.notes[before...].filter(\.said).compactMap(\.reading)
    }
}
