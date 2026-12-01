import AVFoundation
import CoreVideo
import Foundation
import Testing
import simd
@testable import CVPipeline

@Suite("LiveShotReader")
struct LiveShotReaderTests {
    // Taking camera pictures

    @Test("the first 8 pictures give nothing, because the spotter needs 9")
    func firstEightPictures() throws {
        let run = try film([firstShot], frames: [204..<212])

        #expect(run.said.isEmpty)
        #expect(run.notes.isEmpty)
    }

    @Test("one shot gives one speed, on the picture at 1.525 s and never again, the same as reading the whole video")
    func oneShotOnce() throws {
        let run = try film([firstShot], frames: [204..<421])
        let said = try #require(run.said.first)

        #expect(run.said.count == 1)
        #expect(abs(said.time - 366.0 / 240) < 1e-9)
        #expect(run.afterStop.count == 1)
        #expect(said.reading.mph == run.afterStop.first?.mph)
    }

    @Test("two shots give two speeds, in order, the same as reading the whole video")
    func twoShots() throws {
        let run = try film([firstShot, secondShot], frames: [204..<421, 924..<1141])

        #expect(run.said.count == 2)
        #expect(run.said.map(\.reading.mph) == run.afterStop.map(\.mph))
        #expect(run.said.map(\.time) == run.said.map(\.time).sorted())
    }

    @Test("a picture of the wrong size gives nothing and doesn't crash")
    func wrongSizePicture() throws {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, nil, &made)
        let small = try #require(made)
        var reader = LiveShotReader(lane: lane, pose: phone(), scale: 1)
        var said: [ShotReading] = []
        for index in 0..<20 { said += reader.feed(small, time: Double(index) / 240) }

        #expect(said.isEmpty)
        #expect(reader.notes.isEmpty)
    }

    // Blinks

    @Test("a picture dropped during the shot keeps it quiet, with its speed kept in the note")
    func blinkDuringShot() throws {
        let run = try film([firstShot], frames: [204..<421], dropped: [264])
        let note = try #require(run.notes.first)

        #expect(run.said.isEmpty)
        #expect(note.framesLost == 1)
        #expect(note.reading != nil)
    }

    @Test("3 pictures dropped at 0.5 s, before the shot, don't keep it quiet")
    func blinkBeforeShot() throws {
        #expect(try film([firstShot], frames: [108..<421], dropped: [120, 121, 122]).said.count == 1)
    }

    @Test("a blink during the first shot doesn't keep the next shot quiet")
    func blinkDoesNotSpread() throws {
        let run = try film([firstShot, secondShot], frames: [204..<421, 924..<1141], dropped: [264])

        #expect(run.notes.map(\.said) == [false, true])
        #expect(run.said.count == 1)
        #expect((run.said.first?.time ?? 0) > 4)
    }

    @Test("5 pictures dropped before the very first one don't keep a shot quiet")
    func blinksBeforeFirstPicture() throws {
        #expect(try film([firstShot], frames: [108..<421], droppedBeforeStart: 5).said.count == 1)
    }

    // Handing in darkness directly

    @Test("darkness handed in directly gives the same speed as the camera pictures")
    func darknessHandedIn() throws {
        let fromPictures = try film([firstShot], frames: [204..<421])
        let fromDarkness = try film([firstShot], frames: [204..<421], handInDarkness: true)

        #expect(fromDarkness.said.count == 1)
        #expect(fromDarkness.said.first?.reading.mph == fromPictures.said.first?.reading.mph)
    }

    // Your real videos

    @Test("your 9 Nov 16 videos read live give the same 19 shots as reading the whole video, each within 0.1 mph",
          .enabled(if: realVideosRequested))
    func nov16LiveMatchesAfterStop() async throws {
        var total = 0
        for clip in try nov16Clips() {
            let url = rinkClips.appendingPathComponent(clip.clip)
            let afterStop = try #require(try await ShotReader.read(url, taps: clip.net.taps, lens: iPhone))
            let live = try await liveSpeeds(url, taps: clip.net.taps, dropping: 0)

            #expect(live.count == afterStop.count, "\(clip.clip)")
            for (one, other) in zip(live, afterStop) {
                #expect(abs(one.releaseTime - other.releaseTime) < 0.05, "\(clip.clip)")
                #expect(abs(one.mph - other.mph) <= 0.1, "\(clip.clip): \(one.mph) live, \(other.mph) after Stop")
            }
            total += live.count
        }
        #expect(total == 19)
    }

    @Test("with 1% of pictures dropped at random, every speed said out loud is still within 0.1 mph of reading the whole video",
          .enabled(if: realVideosRequested))
    func droppedPicturesNeverGiveAWrongSpeed() async throws {
        for (index, clip) in try nov16Clips().enumerated() {
            let url = rinkClips.appendingPathComponent(clip.clip)
            let afterStop = try #require(try await ShotReader.read(url, taps: clip.net.taps, lens: iPhone))
            let live = try await liveSpeeds(url, taps: clip.net.taps, dropping: 0.01, seed: UInt64(index + 1))

            for one in live {
                #expect(afterStop.contains { abs($0.releaseTime - one.releaseTime) < 0.05 && abs($0.mph - one.mph) <= 0.1 },
                        "\(clip.clip): said \(one.mph)")
            }
        }
    }

    // Any distance

    @Test("a phone that sees the net 2× bigger: a 90 mph shot from 8 ft is said live at the same speed as reading the whole video, and today's limits miss it")
    func closePhone() throws {
        let run = try filmZoomed(2, aim: Vec3(36, 48, 8)) {
            puckSpots(mph: 90, aim: lowShot, release: 1, from: Vec3(36, 96, 0.75), camera: $0)
        }

        #expect(run.today.isEmpty)
        #expect(run.said.count == 1)
        #expect(run.said.map(\.mph) == run.afterStop.map(\.mph))
    }

    @Test("a phone that sees the net half size: a 50 mph shot from 16 ft is said live at the same speed as reading the whole video, and today's limits miss it")
    func farPhone() throws {
        let run = try filmZoomed(0.5) { puckSpots(mph: 50, aim: lowShot, release: 1, camera: $0) }

        #expect(run.today.isEmpty)
        #expect(run.said.count == 1)
        #expect(run.said.map(\.mph) == run.afterStop.map(\.mph))
    }

    // Speed math done later, off the camera's line

    @Test("the speed math gives the same speed, spot and time when it's worked out later")
    func sameNoteLater() throws {
        let now = try film([firstShot], frames: [204..<421])
        let later = try film([firstShot], frames: [204..<421], readsLater: true)
        let one = try #require(now.notes.first?.reading), other = try #require(later.notes.first?.reading)

        #expect(later.notes.count == 1)
        #expect(one.mph == other.mph && one.hit == other.hit && one.releaseTime == other.releaseTime)
    }

    @Test("shots waiting for the speed math are handed over in order, once")
    func decidedInOrderOnce() throws {
        let run = try film([firstShot, secondShot], frames: [204..<421, 924..<1141], readsLater: true)

        #expect(run.decided.count == 2)
        #expect(run.decided.map(\.decidedAt) == run.decided.map(\.decidedAt).sorted())
        #expect(run.handedOverAgain == 0)
    }

    // Frames lost after the puck hits the net

    @Test("a frame lost 10 frames after the puck was last seen doesn't keep the shot quiet")
    func lateLostFrame() throws {
        let last = Int((firstShot.last!.t * 240).rounded())

        #expect(try film([firstShot], frames: [204..<421], dropped: [last + 10]).said.count == 1)
    }

    @Test("a frame lost 6 frames after the puck was last seen still keeps it quiet, and 7 frames after doesn't")
    func lateLostFrameLimit() throws {
        let last = Int((firstShot.last!.t * 240).rounded())

        #expect(try film([firstShot], frames: [204..<421], dropped: [last + 6]).said.isEmpty)
        #expect(try film([firstShot], frames: [204..<421], dropped: [last + 7]).said.count == 1)
    }

    @Test("your 9 Nov 16 videos with 1% of frames lost at random, 3 tries each: at least 5 of 19 said live on average, none wrong",
          .enabled(if: realVideosRequested))
    func nov16LostFramesSaidLive() async throws {
        var said = 0
        for (index, clip) in try nov16Clips().enumerated() {
            let url = rinkClips.appendingPathComponent(clip.clip)
            let afterStop = try #require(try await ShotReader.read(url, taps: clip.net.taps, lens: iPhone))
            let tries = try await liveSpeeds(url, taps: clip.net.taps, dropping: 0.01, seeds: (1...3).map { UInt64(index * 10 + $0) })
            for live in tries {
                for one in live {
                    #expect(afterStop.contains { abs($0.releaseTime - one.releaseTime) < 0.05 && abs($0.mph - one.mph) <= 0.1 },
                            "\(clip.clip): said \(one.mph)")
                }
                said += live.count
            }
        }

        #expect(said >= 15, "\(said) of 57 said live")
    }

    // Starting from the net frame

    @Test("the live reader starts from the corners it's given, without snapping them again")
    func startsFromGivenCorners() throws {
        let reader = try #require(LiveShotReader(firstFrame: try grayCameraFrame(), corners: nov16FirstTaps, lens: iPhone))

        #expect(reader.corners == nov16FirstTaps)
    }

    @Test("4 corners in a straight line can't be a net, so the live reader doesn't start")
    func tapsInALine() throws {
        #expect(LiveShotReader(firstFrame: try grayCameraFrame(), corners: inALine, lens: iPhone) == nil)
    }
}

@Suite("LiveSpeeds")
struct LiveSpeedsTests {
    // Starting with the video

    @Test("a pretend shot before you press record isn't said")
    func beforeRecord() async throws {
        let heard = Heard(), live = pretendLive(heard)
        _ = try filmLive(live, [firstShot], frames: [204..<421])
        await settle()

        #expect(heard.speeds.isEmpty)
        #expect(live.said.isEmpty)
    }

    @Test("when the phone says the video started at 100.000 s, the shot's time matches reading the whole video within 1 frame")
    func timesLineUp() throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 100)
        let run = try filmLive(live, [firstShot], frames: [204..<421], clock: 100)
        let afterStop = try #require(run.afterStop.first)

        #expect(live.said.count == 1)
        #expect(abs((live.said.first ?? 0) - afterStop.releaseTime) <= 1.0 / 240)
    }

    @Test("on iOS 17 to 18.1, reading starting 12 frames (0.05 s) late says the shot once and saves it once")
    func lateStart() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: nil)
        _ = try filmLive(live, [firstShot], frames: [0..<421], clock: 100, handOverFrom: 12)
        await settle()

        #expect(heard.speeds.count == 1)
        #expect(live.readings.count == 1)
    }

    @Test("your 9 Nov 16 videos: the live reader starts from the locked corners on the first picture and follows the net within 5 pixels",
          .enabled(if: realVideosRequested))
    func nov16NetFrame() async throws {
        for clip in try nov16Clips() {
            let url = rinkClips.appendingPathComponent(clip.clip)
            let corners = try await locked(clip)
            let live = LiveSpeeds(corners: corners, lens: iPhone, say: Heard().say)
            live.start(videoStart: 0)
            var first: [Vec2] = [], farthest = 0.0
            try await eachCameraFrame(url) { frame, time in
                live.frame(frame, time: time)
                if first.isEmpty { first = live.corners }
                farthest = max(farthest, zip(live.corners, corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? .infinity)
            }

            #expect(first == corners, "\(clip.clip)")
            #expect(farthest <= 5, "\(clip.clip)")
        }
    }

    @Test("reading starts on the first picture from your locked corners, so a shot half a second in is said")
    func startsOnFirstPicture() async throws {
        let heard = Heard(), corners = netCorners(), live = followingLive(corners, heard)
        live.start(videoStart: 0)
        let camera = try NetCamera(corners: corners, marksMoved: Vec2(-5, 0))
        camera.film(live, shots: [puckSpots(mph: 60, aim: lowShot, release: 0.5)], frames: 0..<360)
        await settle()

        #expect(live.corners == corners)
        #expect(heard.speeds.count == 1)
        #expect(live.said.allSatisfy { abs($0 - 0.5) <= 0.05 } && live.said.count == 1)
    }

    @Test("after the tripod turns a little, moving the net about 40 pixels right and 10 down, a 60 mph shot reads the same")
    func turnedTripod() async throws {
        let still = try await turnedRun(turning: false), turned = try await turnedRun(turning: true)
        let stillShot = try #require(still.first), turnedShot = try #require(turned.first)

        #expect(still.count == 1 && turned.count == 1)
        #expect(abs(turnedShot.mph - stillShot.mph) <= 0.1, "still \(stillShot.mph), turned \(turnedShot.mph)")
        #expect(hypot(turnedShot.hit.x - stillShot.hit.x, turnedShot.hit.y - stillShot.hit.y) <= 1)
    }

    // Your measured height

    @Test("with your height, a 60 mph shot from 25 ft to the side at a net leaning back 2 degrees reads within 0.1 mph of a straight net")
    func leaningNetSpeed() throws {
        let straight = try filmLeaningNet(lean: 0, height: 60), leaning = try filmLeaningNet(lean: 2, height: 60)
        let straightShot = try #require(straight.first), leaningShot = try #require(leaning.first)

        #expect(straight.count == 1 && leaning.count == 1)
        #expect(abs(leaningShot.mph - straightShot.mph) <= 0.1, "straight \(straightShot.mph), leaning \(leaningShot.mph)")
    }

    @Test("with your height, the same shot aimed 6 in inside the far post lands within 1 in of the straight net's dot, on the net")
    func leaningNetDot() throws {
        let straight = try filmLeaningNet(lean: 0, height: 60, aim: farPostShot)
        let leaning = try filmLeaningNet(lean: 2, height: 60, aim: farPostShot)
        let straightShot = try #require(straight.first), leaningShot = try #require(leaning.first)

        #expect(straight.count == 1 && leaning.count == 1)
        #expect(simd_distance(leaningShot.hit, straightShot.hit) <= 1, "straight \(straightShot.hit), leaning \(leaningShot.hit)")
        #expect((0.0...72).contains(leaningShot.hit.x) && (0.0...48).contains(leaningShot.hit.y))
    }

    @Test("with your height, after the tripod turns a little, moving the net about 40 pixels right and 10 down, a 60 mph shot reads the same")
    func turnedTripodWithHeight() async throws {
        let still = try await turnedRun(turning: false, height: 61.5), turned = try await turnedRun(turning: true, height: 61.5)
        let stillShot = try #require(still.first), turnedShot = try #require(turned.first)

        #expect(still.count == 1 && turned.count == 1)
        #expect(abs(turnedShot.mph - stillShot.mph) <= 0.1, "still \(stillShot.mph), turned \(turnedShot.mph)")
    }

    @Test("with no height, the leaning net's shot reads exactly as it does from today's camera guess")
    func noHeightIsToday() throws {
        let camera = phone(at: testerSpot), corners = leaningNetCorners(camera, lean: 2)
        let shot = puckSpots(mph: 60, aim: lowShot, release: 0.5, camera: camera), searched = shotStrip(shot)
        let guess = try #require(CameraPose(corners: corners, lens: iPhone))
        let following = try filmNet(followingLive(corners, Heard(), lane: searched), corners: corners, shot: shot)
        let today = try filmNet(LiveSpeeds(say: Heard().say) { _ in
            LiveShotReader(lane: searched, pose: guess, scale: ShotReader.netScale(corners), readsLater: true)
        }, corners: corners, shot: shot)
        let followingShot = try #require(following.first), todayShot = try #require(today.first)

        #expect(following.count == 1 && today.count == 1)
        #expect(abs(followingShot.mph - todayShot.mph) <= 1e-9 && simd_distance(followingShot.hit, todayShot.hit) <= 1e-9)
    }

    @Test("the screen gets the net's corners for every picture, held while the net is hidden, and placed right on screen")
    func cornersForTheScreen() throws {
        let corners = netCorners(), live = followingLive(corners, Heard())
        live.start(videoStart: 0)
        let camera = try NetCamera(corners: corners)
        var seen: [[Vec2]] = []
        camera.film(live, shots: [], frames: 0..<480, hidden: 200..<224, after: { seen.append(live.corners) },
                    moved: { Vec2(Double($0 / 10), 0) })
        let looks = stride(from: 0, to: 480, by: NetTracker.checkEvery).filter { !(200..<224).contains($0) }
        let screenSpot = ScreenTaps.screenPoint(of: Vec2(960, 540), screen: Vec2(844, 390))
        func onNet(_ picture: Int) -> Bool {
            let moved = Double(picture / 10)
            return zip(seen[picture], corners).allSatisfy { found, start in abs(found.x - start.x - moved) <= 0.5 && abs(found.y - start.y) <= 0.5 }
        }

        #expect(seen.count == 480 && seen.allSatisfy { $0.count == 4 })
        #expect(looks.allSatisfy(onNet))
        #expect(seen[200..<224].allSatisfy { $0 == seen[199] })
        #expect(abs(screenSpot.x - 422) <= 1e-9 && abs(screenSpot.y - 195) <= 1e-9)
    }

    @Test("4 taps in a straight line say nothing and don't crash")
    func badTaps() async throws {
        let heard = Heard(), live = LiveSpeeds(corners: inALine, lens: iPhone, say: heard.say)
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot], frames: [204..<421])
        await settle()

        #expect(heard.speeds.isEmpty)
    }

    // Saying each speed

    @Test("one shot is said once, on the frame at 1.525 s, at the same speed as reading the whole video")
    func oneShot() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        let run = try filmLive(live, [firstShot], frames: [204..<421])
        await settle()

        #expect(run.saidOn == [366])
        #expect(run.afterStop.count == 1)
        #expect(heard.speeds == run.afterStop.map(\.mph))
    }

    @Test("two shots are both said, in order, once each")
    func twoShots() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        let run = try filmLive(live, [firstShot, secondShot], frames: [204..<421, 924..<1141])
        await settle()

        #expect(heard.speeds.count == 2)
        #expect(heard.speeds == run.afterStop.map(\.mph))
    }

    @Test("a frame the phone drops during the shot keeps it quiet")
    func droppedFrame() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot], frames: [204..<421], dropped: [264])
        await settle()

        #expect(heard.speeds.isEmpty)
        #expect(live.said.isEmpty)
    }

    @Test("frames handed in from the background get said on the main line")
    func saidOnMain() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        try await onBackground { _ = try filmLive(live, [firstShot], frames: [204..<421]) }
        await settle()

        #expect(heard.speeds.count == 1)
        #expect(heard.onMain == [true])
    }

    @Test("a tenth of a second where the reader is held up mid-shot, with the camera's pictures handed over late, gives the same speed and time")
    func heldPictures() async throws {
        func film(holding: Bool) async throws -> (speeds: [Double], readings: [ShotReading]) {
            let heard = Heard(), live = pretendLive(heard)
            live.start(videoStart: 0)
            try await onBackground { _ = try filmLive(live, [firstShot], frames: [204..<421], holdBefore: holding ? 264 : nil) }
            await settle()
            return (heard.speeds, live.readings)
        }
        let plain = try await film(holding: false), held = try await film(holding: true)

        #expect(held.speeds.count == 1 && held.speeds == plain.speeds)
        #expect(held.readings.map(\.releaseTime) == plain.readings.map(\.releaseTime))
    }

    @Test("after Stop, a shot in the frames that keep coming isn't said")
    func framesAfterStop() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        live.stop()
        _ = try filmLive(live, [firstShot], frames: [204..<421])
        await settle()

        #expect(heard.speeds.isEmpty)
    }

    @Test("your Nov 16 video is read at under 4.2 ms a frame on average, fast enough for 240 frames a second",
          .enabled(if: realVideosRequested))
    func keepsUp() async throws {
        let clip = try #require(try nov16Clips().first)
        let live = LiveSpeeds(corners: try await locked(clip), lens: iPhone, say: Heard().say)
        live.start(videoStart: 0)
        let clock = ContinuousClock()
        var spent = Duration.zero, frames = 0
        try await eachCameraFrame(rinkClips.appendingPathComponent(clip.clip)) { frame, time in
            spent += clock.measure { live.frame(frame, time: time) }
            frames += 1
        }

        #expect(frames > 0)
        #expect(spent / max(frames, 1) < .microseconds(4167), "\(spent / max(frames, 1)) a frame over \(frames) frames")
    }

    // Speed math on its own line

    @Test("your Nov 16 video: the puck finder takes under 0.6 ms a frame on average", .enabled(if: realVideosRequested))
    func puckFinderSpeed() async throws {
        let clip = try #require(try nov16Clips().first)
        let pose = try #require(CameraPose(corners: clip.net.taps, lens: iPhone))
        let lane = ShotReader.lane(corners: clip.net.taps, pose: pose)
        var finder = FastFramesBack(rows: lane.rows, columns: lane.columns)
        let clock = ContinuousClock()
        var spent = Duration.zero, frames = 0
        try await eachCameraFrame(rinkClips.appendingPathComponent(clip.clip)) { frame, time in
            CVPixelBufferLockBaseAddress(frame, .readOnly)
            spent += clock.measure { _ = finder.add(frame, time: time) }
            CVPixelBufferUnlockBaseAddress(frame, .readOnly)
            frames += 1
        }

        #expect(frames > 0)
        #expect(spent / max(frames, 1) < .microseconds(600), "\(spent / max(frames, 1)) a frame")
    }

    @Test("your Nov 16 video: every frame where a shot is decided goes back to the camera in under 2 ms",
          .enabled(if: realVideosRequested))
    func decisionFramesAreQuick() async throws {
        let clip = try #require(try nov16Clips().first)
        let live = LiveSpeeds(corners: try await locked(clip), lens: iPhone, say: Heard().say)
        live.start(videoStart: 0)
        let clock = ContinuousClock()
        var slowest = Duration.zero
        try await eachCameraFrame(rinkClips.appendingPathComponent(clip.clip)) { frame, time in
            let before = live.decisions
            let spent = clock.measure { live.frame(frame, time: time) }
            if live.decisions > before { slowest = max(slowest, spent) }
        }

        #expect(live.decisions > 0)
        #expect(slowest < .milliseconds(2), "\(slowest)")
    }

    @Test("a shot decided on the last frame before Stop is still saved")
    func shotDecidedRightBeforeStop() throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot], frames: [204..<367], watchSaid: false)
        live.stop()

        #expect(live.readings.count == 1)
    }

    @Test("with the speed math off the camera's line, two shots are still said in order at the speeds from reading the whole video")
    func twoShotsOffTheLine() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        let run = try filmLive(live, [firstShot, secondShot], frames: [204..<421, 924..<1141])
        await settle()

        #expect(heard.speeds == run.afterStop.map(\.mph))
        #expect(live.readings.map(\.releaseTime) == live.readings.map(\.releaseTime).sorted())
    }

    // Handing back the shots it said

    @Test("one shot said live is handed back with the speed you heard")
    func handsBackOneShot() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot], frames: [204..<421])
        await settle()

        #expect(live.readings.count == 1)
        #expect(live.readings.map(\.mph) == heard.speeds)
    }

    @Test("two shots in a row are handed back in the order they were said")
    func handsBackTwoShots() async throws {
        let heard = Heard(), live = pretendLive(heard)
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot, secondShot], frames: [204..<421, 924..<1141])
        await settle()

        #expect(live.readings.count == 2)
        #expect(live.readings.map(\.mph) == heard.speeds)
    }

    @Test("a shot handed back keeps where it hit the net, for the shot map")
    func handsBackWhereItHit() throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 0)
        let run = try filmLive(live, [firstShot], frames: [204..<421])
        let afterStop = try #require(run.afterStop.first)

        #expect(live.readings.first?.hit == afterStop.hit)
    }

    @Test("with the video starting at 100.000 s, a shot handed back has its time within 1 frame of reading the whole video, for its replay clip")
    func handsBackTheShotsTime() throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 100)
        let run = try filmLive(live, [firstShot], frames: [204..<421], clock: 100)
        let afterStop = try #require(run.afterStop.first)

        #expect(abs((live.readings.first?.releaseTime ?? 0) - afterStop.releaseTime) <= 1.0 / 240)
    }

    @Test("a shot with a dropped frame wasn't said, so it isn't handed back")
    func droppedShotNotHandedBack() throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot], frames: [204..<421], dropped: [264])

        #expect(live.readings.isEmpty)
    }

    @Test("4 taps in a straight line hand back nothing, without a crash")
    func badTapsHandBackNothing() throws {
        let live = LiveSpeeds(corners: inALine, lens: iPhone, say: Heard().say)
        live.start(videoStart: 0)
        _ = try filmLive(live, [firstShot], frames: [204..<421])

        #expect(live.readings.isEmpty)
    }

    @Test("asking for the shots on the main line while frames still arrive never crashes, and the list only grows")
    func readingsWhileFilming() async throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 0)
        async let filmed: Void = onBackground { _ = try filmLive(live, [firstShot, secondShot], frames: [204..<421, 924..<1141]) }
        var counts: [Int] = []
        for _ in 0..<200 {
            counts.append(live.readings.count)
            try await Task.sleep(for: .milliseconds(5))
        }
        try await filmed
        counts.append(live.readings.count)

        #expect(counts == counts.sorted())
        #expect(counts.last == 2)
    }

    @Test("a shot filmed after Stop isn't handed back")
    func afterStopNotHandedBack() throws {
        let live = pretendLive(Heard())
        live.start(videoStart: 0)
        live.stop()
        _ = try filmLive(live, [firstShot], frames: [204..<421])

        #expect(live.readings.isEmpty)
    }

    @Test("your 9 Nov 16 videos read live hand back all 19 shots, missing the radar by 2.68 mph or less, with no second read",
          .enabled(if: realVideosRequested))
    func nov16LiveReadings() async throws {
        var found = 0, extras = 0, misses: [Double] = []
        for clip in try nov16Clips() {
            let url = rinkClips.appendingPathComponent(clip.clip)
            let name = URL(fileURLWithPath: clip.clip).deletingPathExtension().lastPathComponent
            let live = LiveSpeeds(corners: try await locked(clip), lens: iPhone, say: Heard().say)
            live.start(videoStart: 0)
            try await eachCameraFrame(url) { frame, time in live.frame(frame, time: time) }
            live.stop()
            let readings = live.readings
            var matched = Set<Int>()
            for known in nov16Radar where known.clip == name {
                guard let i = readings.indices.first(where: { !matched.contains($0) && abs(readings[$0].releaseTime - known.start) < 0.3 })
                else { continue }
                matched.insert(i)
                found += 1
                misses.append(abs(readings[i].mph - known.radar))
            }
            extras += readings.count - matched.count
        }

        #expect(found == 19)
        #expect(extras == 0)
        #expect(misses.reduce(0, +) / Double(max(misses.count, 1)) <= 2.68, "\(misses.reduce(0, +) / Double(max(misses.count, 1))) mph")
    }

    @Test("your 9 Nov 16 videos: each of the 19 shots is said once and saved once, at the speed you heard",
          .enabled(if: realVideosRequested))
    func nov16SavedShots() async throws {
        var found = 0, extras = 0
        for clip in try nov16Clips() {
            let url = rinkClips.appendingPathComponent(clip.clip)
            let name = URL(fileURLWithPath: clip.clip).deletingPathExtension().lastPathComponent
            let heard = Heard(), live = LiveSpeeds(corners: try await locked(clip), lens: iPhone, say: heard.say)
            live.start(videoStart: 0)
            try await eachCameraFrame(url) { frame, time in live.frame(frame, time: time) }
            live.stop()
            await settle()
            let saved = live.readings

            #expect(saved.map(\.mph) == heard.speeds, "\(clip.clip)")
            var matched = Set<Int>()
            for known in nov16Radar where known.clip == name {
                guard let i = saved.indices.first(where: { !matched.contains($0) && abs(saved[$0].releaseTime - known.start) < 0.3 })
                else { continue }
                matched.insert(i)
                found += 1
            }
            extras += saved.count - matched.count
        }

        #expect(found == 19)
        #expect(extras == 0)
    }
}

private typealias Sighting = (t: Double, spot: Vec2)

// Each Nov 16 shot's Pocket Radar speed and when it left the stick, in seconds into its clip.
private let nov16Radar: [(clip: String, radar: Double, start: Double)] = [
    ("62mph-55mph", 62, 15.94), ("62mph-55mph", 55, 20.67), ("61mph-57mph-63mph", 61, 10.26), ("61mph-57mph-63mph", 57, 17.85),
    ("61mph-57mph-63mph", 63, 23.84), ("50mph-36mph-59mph", 50, 12.05), ("50mph-36mph-59mph", 36, 17.41), ("50mph-36mph-59mph", 59, 21.52),
    ("30mph-25mph", 30, 18.49), ("30mph-25mph", 25, 23.11), ("67mph-63mph", 67, 19.80), ("67mph-63mph", 63, 23.75),
    ("63mph-62mph", 63, 11.49), ("63mph-62mph", 62, 14.69), ("62mph-72mph", 62, 16.85), ("62mph-72mph", 72, 20.37),
    ("74mph-62mph", 74, 27.10), ("74mph-62mph", 62, 31.65), ("54mph-65mph", 54, 21.28), ("54mph-65mph", 65, 25.59),
]
private let nov16FirstTaps = [Vec2(1579.4, 538.2), Vec2(1812.8, 562.6), Vec2(1806.8, 926.0), Vec2(1575.8, 807.0)]
private let inALine = (0..<4).map { Vec2(500 + 100 * Double($0), 500) }

private let iPhone = Lens(zoom: 1470.2, centerX: 960, centerY: 540)
private let lowShot = Vec3(-6, -192, 16)
private let firstShot = puckSpots(mph: 60, aim: lowShot, release: 1)
private let secondShot = puckSpots(mph: 40, aim: Vec3(10, -192, 30), release: 4)
private let realVideosRequested = ProcessInfo.processInfo.environment["CHEDDAR_REAL_VIDEOS"] == "1"
private let rinkClips = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("videos/rink-clips")

// The search strip around where the pretend shots fly, kept small so the tests stay quick.
private let lane: (rows: Range<Int>, columns: Range<Int>) = {
    let spots = (firstShot + secondShot).map(\.spot)
    let xs = spots.map(\.x), ys = spots.map(\.y)
    return (max(0, Int(ys.min()!) - 30)..<min(1080, Int(ys.max()!) + 31), max(0, Int(xs.min()!) - 30)..<min(1920, Int(xs.max()!) + 31))
}()

private func phone(at spot: Vec3 = Vec3(263, 115, 61.5), aim: Vec3 = Vec3(36, 60, 20), lens: Lens = iPhone) -> CameraPose {
    let forward = simd_normalize(aim - spot)
    let level = simd_normalize(Vec3(-forward.y, forward.x, 0))
    let down = simd_normalize(Vec3(0, 0, -1) + forward.z * forward)
    return CameraPose(position: spot, toCamera: simd_double3x3(rows: [level, down, forward]), lens: lens)
}

// Where the phone sees a made-up shot from 16 ft out, frame by frame (the same flight as the ShotReader tests).
private func puckSpots(mph: Double, aim: Vec3, release: Double, from start: Vec3 = Vec3(36, 192, 0.75),
                       camera: CameraPose = phone()) -> [Sighting] {
    let step = 1e-5
    var spot = start, velocity = simd_normalize(aim) * mph * 17.6, time = 0.0, frame = 2
    var spots: [Sighting] = []
    while spot.y > -6 && time < 1 {
        if time >= Double(frame) / 240 {
            spots.append((release + Double(frame) / 240, camera.pixel(of: spot)))
            frame += 1
        }
        velocity += step * (Vec3(0, 0, -386.09) - 1.3e-4 * simd_length(velocity) * velocity)
        spot += step * velocity
        time += step
    }
    return spots
}

private struct Filmed {
    var said: [(time: Double, reading: ShotReading)] = []
    var notes: [ShotLogic.Note] = []
    var afterStop: [ShotReading] = []
    var decided: [ShotLogic.Decided] = []  // with readsLater, the shots handed over for the speed math
    var handedOverAgain = 0  // shots handed over a second time, which should be none
}

// Films the pretend shots as 1920×1080 pictures, a dark 12×12 puck on light ice, and feeds them to a live reader one at a
// time. The after-Stop answer reads the same pictures the after-Stop way: every spot frame first, then the shots.
private func film(_ shots: [[Sighting]], frames: [Range<Int>], dropped: Set<Int> = [], droppedBeforeStart: Int = 0,
                  handInDarkness: Bool = false, readsLater: Bool = false) throws -> Filmed {
    var byFrame: [Int: [Vec2]] = [:]
    for (t, spot) in shots.joined() { byFrame[Int((t * 240).rounded()), default: []].append(spot) }
    let camera = try Camera()
    var reader = LiveShotReader(lane: lane, pose: phone(), scale: 1, readsLater: readsLater)
    var everyFrame = FastFramesBack(rows: lane.rows, columns: lane.columns)
    var spotFrames: [SpotFrame] = []
    var darkness = [UInt8](repeating: 0, count: lane.rows.count * lane.columns.count)
    var filmed = Filmed()
    if droppedBeforeStart > 0 { reader.noteDropped(droppedBeforeStart) }
    for index in frames.joined() {
        let time = Double(index) / 240
        camera.show(byFrame[index] ?? [])
        CVPixelBufferLockBaseAddress(camera.frame, .readOnly)
        if let spots = everyFrame.add(camera.frame, time: time) { spotFrames.append(spots) }
        if handInDarkness {
            darkness.withUnsafeMutableBufferPointer {
                FastFramesBack.storeDarkness(camera.frame, rows: lane.rows, columns: lane.columns, into: $0.baseAddress!)
            }
        }
        CVPixelBufferUnlockBaseAddress(camera.frame, .readOnly)
        if dropped.contains(index) {
            reader.noteDropped()
            continue
        }
        let said = handInDarkness ? darkness.withUnsafeBufferPointer { reader.feed(darkness: $0.baseAddress!, time: time) }
                                  : reader.feed(camera.frame, time: time)
        filmed.said += said.map { (time, $0) }
    }
    if readsLater {
        filmed.decided = reader.takeDecided()
        filmed.handedOverAgain = reader.takeDecided().count
        filmed.notes = filmed.decided.map(reader.fitter.note)
    } else {
        filmed.notes = reader.notes
    }
    filmed.afterStop = ShotReader.shots(in: spotFrames, pose: phone(), scale: 1)
    return filmed
}

// One 1920×1080 picture, repainted where the puck was and is, so each new frame costs a few hundred pixels.
private final class Camera {
    let frame: CVPixelBuffer
    private let size: Int  // the puck's width and height in pixels
    private var drawn: [(x: Int, y: Int)] = []

    init(size: Int = 12) throws {
        self.size = size
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, nil, &made)
        frame = try #require(made)
        CVPixelBufferLockBaseAddress(frame, [])
        memset(CVPixelBufferGetBaseAddress(frame)!, 170, CVPixelBufferGetBytesPerRow(frame) * 1080)
        CVPixelBufferUnlockBaseAddress(frame, [])
    }

    func show(_ spots: [Vec2]) {
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        for corner in drawn { paint(corner, 170) }
        drawn = spots.map { (Int($0.x.rounded()) - size / 2, Int($0.y.rounded()) - size / 2) }
        for corner in drawn { paint(corner, 20) }
    }

    private func paint(_ corner: (x: Int, y: Int), _ value: UInt8) {
        let pixels = CVPixelBufferGetBaseAddress(frame)!.assumingMemoryBound(to: UInt8.self)
        let rowLength = CVPixelBufferGetBytesPerRow(frame)
        for y in max(corner.y, 0)..<min(corner.y + size, 1080) {
            for x in max(corner.x, 0)..<min(corner.x + size, 1920) {
                memset(pixels + y * rowLength + x * 4, Int32(value), 3)
            }
        }
    }
}

// Films one pretend shot through a lens that makes the net look `zoom` times as big as on Nov 16, with the puck drawn to
// match, then reads it live, after Stop, and after Stop with today's fixed pixel limits.
private func filmZoomed(_ zoom: Double, aim: Vec3 = Vec3(36, 60, 20), shot: (CameraPose) -> [Sighting]) throws
    -> (said: [ShotReading], afterStop: [ShotReading], today: [ShotReading]) {
    let pose = phone(aim: aim, lens: Lens(zoom: 1470.2 * zoom, centerX: 960, centerY: 540))
    let spots = shot(pose)
    let xs = spots.map(\.spot.x), ys = spots.map(\.spot.y)
    try #require(xs.allSatisfy { (20...1900).contains($0) } && ys.allSatisfy { (20...1060).contains($0) })
    let pad = 30 * max(1, zoom)
    let rows = max(0, Int(ys.min()! - pad))..<min(1080, Int(ys.max()! + pad) + 1)
    let columns = max(0, Int(xs.min()! - pad))..<min(1920, Int(xs.max()! + pad) + 1)
    var byFrame: [Int: [Vec2]] = [:]
    for (t, spot) in spots { byFrame[Int((t * 240).rounded()), default: []].append(spot) }
    let camera = try Camera(size: Int((12 * zoom).rounded()))
    var reader = LiveShotReader(lane: (rows, columns), pose: pose, scale: zoom)
    var following = FastFramesBack(rows: rows, columns: columns, scale: zoom), fixed = FastFramesBack(rows: rows, columns: columns)
    var followingFrames: [SpotFrame] = [], fixedFrames: [SpotFrame] = [], said: [ShotReading] = []
    for index in (byFrame.keys.min()! - 48)...(byFrame.keys.max()! + 120) {
        let time = Double(index) / 240
        camera.show(byFrame[index] ?? [])
        CVPixelBufferLockBaseAddress(camera.frame, .readOnly)
        if let spotFrame = following.add(camera.frame, time: time) { followingFrames.append(spotFrame) }
        if let spotFrame = fixed.add(camera.frame, time: time) { fixedFrames.append(spotFrame) }
        CVPixelBufferUnlockBaseAddress(camera.frame, .readOnly)
        said += reader.feed(camera.frame, time: time)
    }
    return (said, ShotReader.shots(in: followingFrames, pose: pose, scale: zoom), todaysShots(fixedFrames, pose: pose, scale: zoom))
}

// The after-Stop read with today's fixed pixel limits, where only the fit limit grows with the net.
private func todaysShots(_ frames: [SpotFrame], pose: CameraPose, scale: Double) -> [ShotReading] {
    let direction = ShotReader.towardNet(pose)
    return ShotFinder.flights(frames, towardNet: direction).compactMap { flight in
        guard let track = PuckTrack.exact(flight, frames: frames, towardNet: direction), let fit = ShotFit.read(track, pose: pose),
              ShotReader.keeps(fit, scale: scale) else { return nil }
        return ShotReading(releaseTime: fit.releaseTime, mph: fit.mph, hit: fit.hit, slid: fit.slid)
    }
}

private struct TappedClip: Decodable {
    struct Point: Decodable { let x: Double, y: Double }
    struct Net: Decodable {
        let leftTop: Point, rightTop: Point, rightBottom: Point, leftBottom: Point
        var taps: [Vec2] { [leftTop, rightTop, rightBottom, leftBottom].map { Vec2($0.x, $0.y) } }
    }
    let clip: String
    let net: Net
}

private func nov16Clips() throws -> [TappedClip] {
    try JSONDecoder().decode([TappedClip].self, from: Data(contentsOf: rinkClips.appendingPathComponent("1x-measured-nov16/net-corners.json")))
}

// Reads a real video live, the way the camera hands over its frames, and returns the speeds said out loud.
private func liveSpeeds(_ url: URL, taps: [Vec2], dropping rate: Double, seed: UInt64 = 1) async throws -> [ShotReading] {
    var corners = taps
    if let still = try await Clip.picture(url, at: 1.0), let better = NetCorners.refine(taps, picture: still) { corners = better }
    let pose = try #require(CameraPose(corners: corners, lens: iPhone))
    var reader = LiveShotReader(lane: ShotReader.lane(corners: corners, pose: pose), pose: pose, scale: ShotReader.netScale(corners))
    var random = SplitMix(state: seed)
    var said: [ShotReading] = []
    try await eachCameraFrame(url) { frame, time in
        if random.next() < rate {
            reader.noteDropped()
        } else {
            said += reader.feed(frame, time: time)
        }
    }
    return said
}

// The same with several drop patterns at once, one live reader each, so the video is read only once.
private func liveSpeeds(_ url: URL, taps: [Vec2], dropping rate: Double, seeds: [UInt64]) async throws -> [[ShotReading]] {
    var corners = taps
    if let still = try await Clip.picture(url, at: 1.0), let better = NetCorners.refine(taps, picture: still) { corners = better }
    let pose = try #require(CameraPose(corners: corners, lens: iPhone))
    let lane = ShotReader.lane(corners: corners, pose: pose), scale = ShotReader.netScale(corners)
    var readers = seeds.map { _ in LiveShotReader(lane: lane, pose: pose, scale: scale) }
    var randoms = seeds.map { SplitMix(state: $0) }
    var said = seeds.map { _ in [ShotReading]() }
    try await eachCameraFrame(url) { frame, time in
        for index in readers.indices {
            if randoms[index].next() < rate {
                readers[index].noteDropped()
            } else {
                said[index] += readers[index].feed(frame, time: time)
            }
        }
    }
    return said
}

// Each frame of a video in the camera's own 420 format, with its time.
private func eachCameraFrame(_ url: URL, _ body: (CVPixelBuffer, Double) throws -> Void) async throws {
    let asset = AVURLAsset(url: url)
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { return }
    let duration = try await asset.load(.duration).seconds
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
    ])
    output.alwaysCopiesSampleData = false
    reader.add(output)
    reader.startReading()
    var more = true
    while more {
        try autoreleasepool {
            guard let sample = output.copyNextSampleBuffer() else { more = false; return }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard (0..<duration).contains(time), let frame = CMSampleBufferGetImageBuffer(sample) else { return }
            try body(frame, time)
        }
    }
}

// Repeatable random numbers from 0 to 1.
private struct SplitMix {
    var state: UInt64

    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(UInt64(1) << 53)
    }
}

private struct FilmedLive {
    var saidOn: [Int] = []  // the frames right after which a speed was said
    var afterStop: [ShotReading] = []
}

// Films the pretend shots and hands each frame to LiveSpeeds the way the camera does, on the phone's clock: the frame's
// time in the video plus `clock`. Frames before `handOverFrom` are filmed but never handed over. Before `holdBefore` the
// reader is held up for a tenth of a second, so the frames after it are handed over late. The after-Stop answer reads every
// filmed frame.
private func filmLive(_ live: LiveSpeeds, _ shots: [[Sighting]], frames: [Range<Int>], clock: Double = 0,
                      handOverFrom: Int = 0, dropped: Set<Int> = [], watchSaid: Bool = true, holdBefore: Int? = nil) throws -> FilmedLive {
    var byFrame: [Int: [Vec2]] = [:]
    for (t, spot) in shots.joined() { byFrame[Int((t * 240).rounded()), default: []].append(spot) }
    let camera = try Camera()
    var everyFrame = FastFramesBack(rows: lane.rows, columns: lane.columns)
    var spotFrames: [SpotFrame] = []
    var filmed = FilmedLive()
    for index in frames.joined() {
        let time = Double(index) / 240
        camera.show(byFrame[index] ?? [])
        CVPixelBufferLockBaseAddress(camera.frame, .readOnly)
        if let spots = everyFrame.add(camera.frame, time: time) { spotFrames.append(spots) }
        CVPixelBufferUnlockBaseAddress(camera.frame, .readOnly)
        guard index >= handOverFrom else { continue }
        if index == holdBefore { Thread.sleep(forTimeInterval: 0.1) }
        if dropped.contains(index) {
            live.dropped()
            continue
        }
        guard watchSaid else {
            live.frame(camera.frame, time: clock + time)
            continue
        }
        let before = live.said.count
        live.frame(camera.frame, time: clock + time)
        if live.said.count > before { filmed.saidOn.append(index) }
    }
    filmed.afterStop = ShotReader.shots(in: spotFrames, pose: phone(), scale: 1)
    return filmed
}

// A LiveSpeeds whose live reader searches the small strip around the pretend shots, so the tests stay quick.
private func pretendLive(_ heard: Heard) -> LiveSpeeds {
    LiveSpeeds(say: heard.say) { _ in LiveShotReader(lane: lane, pose: phone(), scale: 1, readsLater: true) }
}

// Stands in for the voice: keeps each speed it's asked to say, and whether it was asked on the main line.
private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var spoken: [Double] = [], mainLine: [Bool] = []

    var speeds: [Double] { lock.withLock { spoken } }
    var onMain: [Bool] { lock.withLock { mainLine } }

    var say: @MainActor @Sendable ([Double]) -> Void {
        { speeds in
            self.lock.withLock {
                self.spoken += speeds
                self.mainLine.append(Thread.isMainThread)
            }
        }
    }
}

// Waits until the main line has done everything it was asked to before now.
private func settle() async {
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async { done.resume() }
    }
}

// Runs the work on a background line, the way the camera hands over frames, and waits for it.
private func onBackground(_ work: @escaping @Sendable () throws -> Void) async throws {
    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
        DispatchQueue.global().async {
            do {
                try work()
                done.resume()
            } catch {
                done.resume(throwing: error)
            }
        }
    }
}

private struct FrameFound: Error {}

// The first frame at or after this time, in the camera's own 420 format.
private func cameraFrame(_ url: URL, at wanted: Double) async throws -> CVPixelBuffer? {
    var found: CVPixelBuffer?
    do {
        try await eachCameraFrame(url) { frame, time in
            guard time >= wanted else { return }
            found = frame
            throw FrameFound()
        }
    } catch is FrameFound {}
    return found
}

// A LiveSpeeds started from the corners and following the net, like the app's, at the measured height when one is given,
// but searching a small strip so the tests stay quick.
private func followingLive(_ corners: [Vec2], _ heard: Heard, lane: (rows: Range<Int>, columns: Range<Int>) = lane,
                           height: Double? = nil) -> LiveSpeeds {
    LiveSpeeds(say: heard.say) { LiveShotReader(firstFrame: $0, corners: corners, lens: iPhone, height: height, readsLater: true, lane: lane) }
}

// Films the 60 mph shot from the made-up phone, turning the tripod partway through when asked, and hands back the shots
// saved.
private func turnedRun(turning: Bool, height: Double? = nil) async throws -> [ShotReading] {
    let corners = netCorners(), live = followingLive(corners, Heard(), lane: turnLane, height: height)
    live.start(videoStart: 0)
    let camera = try NetCamera(corners: corners)
    let shot = puckSpots(mph: 60, aim: lowShot, release: 3, camera: turning ? turnedPhone(1) : phone())
    camera.film(live, shots: [shot], frames: 0..<1_008, netAt: { frame in
        netCorners(turnedPhone(turning ? min(max(Double(frame - 480) / 48, 0), 1) : 0))
    })
    await settle()
    return live.readings
}

// The tester spot: 25 ft to the side of the net, on a 5 ft tripod.
private let testerSpot = Vec3(335, 110.5, 60)

// A shot from 16 ft out that crosses the goal line about 6 in inside the post farther from the tester spot.
private let farPostShot = Vec3(-30, -192, 23)

// Where the phone sees the net's 4 corners when its top tips back `lean` degrees (forward when negative).
private func leaningNetCorners(_ camera: CameraPose, lean: Double) -> [Vec2] {
    let angle = lean * .pi / 180, top = Vec3(0, -48 * sin(angle), 48 * cos(angle))
    return [top, top + Vec3(72, 0, 0), Vec3(72, 0, 0), Vec3(0, 0, 0)].map { camera.pixel(of: $0) }
}

// The search strip around a pretend shot, 30 pixels wider all round, so the tests stay quick.
private func shotStrip(_ shot: [Sighting]) -> (rows: Range<Int>, columns: Range<Int>) {
    let xs = shot.map(\.spot.x), ys = shot.map(\.spot.y)
    return (max(0, Int(ys.min()!) - 30)..<min(1080, Int(ys.max()!) + 31), max(0, Int(xs.min()!) - 30)..<min(1920, Int(xs.max()!) + 31))
}

// Films a pretend shot with a dark mark on each of the net's corners and hands back the shots saved, once the speed math
// in progress is done.
private func filmNet(_ live: LiveSpeeds, corners: [Vec2], shot: [Sighting]) throws -> [ShotReading] {
    live.start(videoStart: 0)
    try NetCamera(corners: corners).film(live, shots: [shot], frames: 0..<480)
    return live.readings
}

// A 60 mph shot from the tester spot at a net leaning back `lean` degrees, read from the net's corners with the height.
private func filmLeaningNet(lean: Double, height: Double?, aim: Vec3 = lowShot) throws -> [ShotReading] {
    let camera = phone(at: testerSpot), corners = leaningNetCorners(camera, lean: lean)
    let shot = puckSpots(mph: 60, aim: aim, release: 0.5, camera: camera)
    return try filmNet(followingLive(corners, Heard(), lane: shotStrip(shot), height: height), corners: corners, shot: shot)
}

// The small strip, stretched to cover the pretend shots after the camera turns.
private let turnLane: (rows: Range<Int>, columns: Range<Int>) = (lane.rows.lowerBound..<min(1080, lane.rows.upperBound + 20),
                                                                  lane.columns.lowerBound..<min(1920, lane.columns.upperBound + 50))

// The made-up phone turned part of the way (0 to 1) toward aiming 29 inches left and 3.5 lower, which moves the net about
// 40 pixels right and 10 down, each corner a little differently.
private func turnedPhone(_ share: Double) -> CameraPose {
    phone(aim: Vec3(36 - 29 * share, 60, 20 - 3.5 * share))
}

// Where the phone sees the net's 4 corners.
private func netCorners(_ camera: CameraPose = phone()) -> [Vec2] {
    [Vec3(0, 0, 48), Vec3(72, 0, 48), Vec3(72, 0, 0), Vec3(0, 0, 0)].map { camera.pixel(of: $0) }
}

// The corners the app would lock before filming: the taps snapped onto the net in the clip's first frame.
private func locked(_ clip: TappedClip) async throws -> [Vec2] {
    let frame = try await cameraFrame(rinkClips.appendingPathComponent(clip.clip), at: 0)
    return NetCorners.lock(frame, taps: clip.net.taps, lens: iPhone) ?? clip.net.taps
}

// A 1920×1080 camera picture with a dark mark on each of the net's corners and the dark puck, moved together when the
// camera moves. Only what moved is repainted, so each frame costs a few thousand pixels.
private final class NetCamera {
    let frame: CVPixelBuffer
    private let marks: [Vec2]
    private var drawn: [(x: Int, y: Int, size: Int)] = []

    init(corners: [Vec2], marksMoved: Vec2 = Vec2(0, 0)) throws {
        marks = corners.map { $0 + marksMoved }
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, nil, &made)
        frame = try #require(made)
        CVPixelBufferLockBaseAddress(frame, [])
        memset(CVPixelBufferGetBaseAddress(frame)!, 170, CVPixelBufferGetBytesPerRow(frame) * 1080)
        CVPixelBufferUnlockBaseAddress(frame, [])
    }

    // Hands each frame to LiveSpeeds the way the camera does. `after` runs once each frame is handed over. netAt says where
    // the net's corners are in each frame, when the camera turns; otherwise they move by `moved`, like the puck.
    func film(_ live: LiveSpeeds, shots: [[Sighting]], frames: Range<Int>, hidden: Range<Int> = 0..<0,
              after: () -> Void = {}, moved: (Int) -> Vec2 = { _ in Vec2(0, 0) }, netAt: ((Int) -> [Vec2])? = nil) {
        var byFrame: [Int: [Vec2]] = [:]
        for (t, spot) in shots.joined() { byFrame[Int((t * 240).rounded()), default: []].append(spot) }
        for index in frames {
            let shift = moved(index), net = netAt?(index) ?? marks.map { $0 + shift }
            show(marks: hidden.contains(index) ? [] : net, puck: (byFrame[index] ?? []).map { $0 + shift })
            live.frame(frame, time: Double(index) / 240)
            after()
        }
    }

    // Each mark is a 16-pixel square drawn with its exact share of each pixel, so a part-pixel move shows up.
    private func show(marks: [Vec2], puck: [Vec2]) {
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        for square in drawn { paint(square, 170) }
        drawn = marks.map(paintMark) + puck.map { (Int($0.x.rounded()) - 6, Int($0.y.rounded()) - 6, 12) }
        for square in drawn.suffix(puck.count) { paint(square, 20) }
    }

    private func paintMark(_ middle: Vec2) -> (x: Int, y: Int, size: Int) {
        let pixels = CVPixelBufferGetBaseAddress(frame)!.assumingMemoryBound(to: UInt8.self)
        let rowLength = CVPixelBufferGetBytesPerRow(frame)
        let left = middle.x - 8, right = middle.x + 8, top = middle.y - 8, bottom = middle.y + 8
        let x0 = Int((left - 0.5).rounded(.down)), y0 = Int((top - 0.5).rounded(.down))
        for y in max(y0, 0)...min(y0 + 18, 1079) {
            let down = max(0, min(bottom, Double(y) + 0.5) - max(top, Double(y) - 0.5))
            for x in max(x0, 0)...min(x0 + 18, 1919) {
                let across = max(0, min(right, Double(x) + 0.5) - max(left, Double(x) - 0.5))
                memset(pixels + y * rowLength + x * 4, Int32((170 - 150 * across * down).rounded()), 3)
            }
        }
        return (x0, y0, 19)
    }

    private func paint(_ square: (x: Int, y: Int, size: Int), _ value: UInt8) {
        let pixels = CVPixelBufferGetBaseAddress(frame)!.assumingMemoryBound(to: UInt8.self)
        let rowLength = CVPixelBufferGetBytesPerRow(frame)
        for y in max(square.y, 0)..<min(square.y + square.size, 1080) {
            for x in max(square.x, 0)..<min(square.x + square.size, 1920) {
                memset(pixels + y * rowLength + x * 4, Int32(value), 3)
            }
        }
    }
}

// A plain gray 1920×1080 frame in the camera's 420 format: no net to find.
private func grayCameraFrame() throws -> CVPixelBuffer {
    var made: CVPixelBuffer?
    CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, nil, &made)
    let frame = try #require(made)
    CVPixelBufferLockBaseAddress(frame, [])
    for plane in 0..<2 {
        memset(CVPixelBufferGetBaseAddressOfPlane(frame, plane)!, 128,
               CVPixelBufferGetBytesPerRowOfPlane(frame, plane) * CVPixelBufferGetHeightOfPlane(frame, plane))
    }
    CVPixelBufferUnlockBaseAddress(frame, [])
    return frame
}

