import CoreML
import Foundation
import Testing
import simd
@testable import CVPipeline

@Suite("NetDotsReader")
struct NetDotsReaderTests {
    // Moving the model from the Mac into the app's code could shift the dots.
    // In: the 5 saved test photos. Right answer: the dots the Mac got from the same model file.
    @Test("the app's dots land where the Mac's did on all 5 test photos")
    func dotsMatchTheMac() throws {
        let reader = try TestModel.reader()
        for photo in try NetDotsPhoto.all() {
            let cutOut = NetCutOut(left: photo.left, top: photo.top, right: photo.right, bottom: photo.bottom)
            let dots = try #require(reader.dots(in: try photo.picture(), cutOut: cutOut))
            // The model moves a dot in steps of half a cut-out pixel. The crop's few-level differences can tip a dot that
            // sits between two steps over by one.
            let oneStep = cutOut.scale / 2 * 2.squareRoot() + 0.001
            var same = 0, seen = 0
            for (i, (dot, mac)) in zip(dots, photo.dotsInPicture).enumerated() where photo.shown[i] == 2 {
                let gap = simd_distance(dot.spot, mac)
                #expect(gap <= oneStep, "\(photo.situation): dot \(i + 1) is \(gap) pixels from the Mac's")
                seen += 1
                if gap < 0.001 { same += 1 }
            }
            #expect(Double(same) >= 0.9 * Double(seen), "\(photo.situation): \(same) of \(seen) seen dots in the same spot")
        }
    }
}

// The app's model file, made ready once for all the tests that need it.
enum TestModel {
    nonisolated(unsafe) private static var made: NetDotsReader?
    private static let lock = NSLock()

    static func reader() throws -> NetDotsReader {
        lock.lock()
        defer { lock.unlock() }
        if let made { return made }
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let compiled = try MLModel.compileModel(at: app.appendingPathComponent("ui/Cheddar/Camera/NetDots.mlpackage"))
        let reader = NetDotsReader(model: try MLModel(contentsOf: compiled))
        made = reader
        return reader
    }
}
