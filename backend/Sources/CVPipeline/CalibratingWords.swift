/*
This file's only job is: pick the words over the ring on the record screen from the camera's looks at the net.

Calibrating only starts once the whole net is in view. One look that can't see the whole net doesn't change the words;
3 in a row, a little over half a second, do.
*/
public struct CalibratingWords: Sendable {
    public enum Words: Equatable, Sendable {
        case putNetInView
        case calibrating
        case calibrated

        public var text: String {
            switch self {
            case .putNetInView: "Please put the whole net in view"
            case .calibrating: "Calibrating"
            case .calibrated: "Calibrated"
            }
        }
    }

    public static let outOfViewInARow = 3
    public private(set) var words = Words.putNetInView
    private var outOfView = 0

    public init() {}

    public mutating func add(_ look: DotCorners.Look) {
        switch look {
        case .found:
            words = .calibrated
            outOfView = 0
        case .unsure:
            words = .calibrating
            outOfView = 0
        case .outOfView:
            outOfView += 1
            if outOfView >= Self.outOfViewInARow { words = .putNetInView }
        }
    }
}
