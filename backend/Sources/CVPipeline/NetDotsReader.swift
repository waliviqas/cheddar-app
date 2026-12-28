import CoreML
import CoreVideo
import Foundation

/*
This file's only job is: run the dot model on a camera picture and give back its 100 dots on that picture, each with how
sure the model is of it.

Dot 1 is the bottom of the post on the picture's left. The dots go up that post, around the corner, across the crossbar
and down the other post to dot 100, along the edge where the frame gives way to the opening.
*/
public struct NetDot: Equatable, Sendable {
    public let spot: Vec2  // camera pixels
    public let sureness: Double  // about 1.08 for a dot the model sees, 0.86 hidden behind something, 0.41 off the picture
}

public final class NetDotsReader: @unchecked Sendable {
    private let model: MLModel
    private let lock = NSLock()  // one picture at a time through the model

    public init(model: MLModel) {
        self.model = model
    }

    // nil when the picture is neither 32BGRA nor the live camera's 420, or the model can't run.
    public func dots(in picture: CVPixelBuffer, cutOut: NetCutOut) -> [NetDot]? {
        guard let cut = cutOut.cut(from: picture) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard let input = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: cut)]),
              let output = try? model.prediction(from: input),
              let spots = output.featureValue(for: "dots")?.multiArrayValue,
              let sureness = output.featureValue(for: "sureness")?.multiArrayValue,
              spots.count == 200, sureness.count == 100 else { return nil }
        return (0..<100).map { i in
            let dot = Vec2(spots[[0, i, 0] as [NSNumber]].doubleValue, spots[[0, i, 1] as [NSNumber]].doubleValue)
            return NetDot(spot: cutOut.pixel(of: dot), sureness: sureness[[0, i] as [NSNumber]].doubleValue)
        }
    }
}
