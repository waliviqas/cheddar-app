import Foundation

/*
This file's only job is: say what one note is — something that happened in the app, when, and its details.
*/
public struct Note: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let time: Date
    public let details: [String: String]

    public init(name: String, details: [String: String] = [:], time: Date = .now) {
        id = UUID()
        self.name = name
        self.time = time
        self.details = details
    }
}

extension Note {
    // One shot the reader decided, said out loud or not. Said only when it's a real shot and no frame was lost near it.
    public static func shot(mph: Double?, kept: Bool, framesLost: Int, capped: Bool) -> Note {
        var details = [
            "speed": mph.map { String(format: "%.1f", $0) } ?? "none",
            "cut off by time limit": capped ? "yes" : "no",
        ]
        let said = kept && framesLost == 0
        details["said out loud"] = said ? "yes" : "no"
        if !said {
            details["why not"] = framesLost > 0 ? "frames skipped: \(framesLost)"
                : mph == nil ? "no speed found" : "missed the net or speed out of range"
        }
        return Note(name: "shot", details: details)
    }
}
