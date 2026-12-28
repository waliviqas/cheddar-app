import CoreVideo
import Foundation
import Testing
@testable import CVPipeline

// The words over the ring on the record screen: calibrating only starts once the whole net is in view.
@Suite("Calibrating words")
struct CalibratingWordsTests {
    private func look(_ situation: String) throws -> DotCorners.Look {
        let reader = try TestModel.reader()
        let photo = try #require(try NetDotsPhoto.all().first { $0.situation == situation })
        let picture = try photo.picture()
        let dots = reader.dots(in: picture, cutOut: photo.cutOut)
        return DotCorners.look(from: dots, width: CVPixelBufferGetWidth(picture), height: CVPixelBufferGetHeight(picture))
    }

    // In: the photo with part of the net off the picture's edge. Right answer: "Please put the whole net in view", ring still.
    @Test("1. net cut off")
    func netCutOff() throws {
        var words = CalibratingWords()
        words.add(try look("cut off"))
        #expect(words.words == .putNetInView)
        #expect(words.words.text == "Please put the whole net in view")
    }

    // In: the net finder finds no net. Right answer: "Please put the whole net in view", ring still.
    @Test("2. no net")
    func noNet() {
        var words = CalibratingWords()
        words.add(DotCorners.look(from: nil, width: 1920, height: 1080))
        #expect(words.words == .putNetInView)
    }

    // In: the photo with a player in front of the net. Right answer: "Calibrating", ring spinning.
    @Test("3. net blocked")
    func netBlocked() throws {
        var words = CalibratingWords()
        words.add(try look("player"))
        #expect(words.words == .calibrating)
        #expect(words.words.text == "Calibrating")
    }

    // In: the photo with the whole net in plain view. Right answer: "Calibrated", and the check shows.
    @Test("4. net clear")
    func netClear() throws {
        var words = CalibratingWords()
        let found = try look("plain")
        words.add(found)
        #expect(words.words == .calibrated)
        if case .found(let corners) = found { #expect(corners.count == 4) } else { Issue.record("no corners") }
    }

    // In: calibrating, then the net leaves the picture, then comes back. Right answer: back to "Please put the whole net in
    // view", then "Calibrating" again.
    @Test("5. phone moves")
    func phoneMoves() {
        var words = CalibratingWords()
        words.add(.unsure)
        #expect(words.words == .calibrating)
        for _ in 0..<CalibratingWords.outOfViewInARow { words.add(.outOfView) }
        #expect(words.words == .putNetInView)
        words.add(.unsure)
        #expect(words.words == .calibrating)
    }

    // In: good, good, one bad look, good. Right answer: "Calibrating" the whole time; only 3 bad looks in a row change it.
    @Test("6. no flicker")
    func noFlicker() {
        var words = CalibratingWords()
        for look in [DotCorners.Look.unsure, .unsure, .outOfView, .unsure, .outOfView, .outOfView] {
            words.add(look)
            #expect(words.words == .calibrating)
        }
    }
}
