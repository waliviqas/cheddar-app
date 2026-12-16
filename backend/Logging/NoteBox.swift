import Foundation

/*
This class's only job is: keep the notes waiting to go to Supabase in a file on the phone, so none are lost with no signal
or when the app closes. A note leaves the file only after the upload says it arrived.
*/
public final class NoteBox {
    private let file: URL
    public private(set) var waiting: [Note]

    public init(folder: URL) {
        file = folder.appending(path: "notes.json")
        waiting = (try? JSONDecoder().decode([Note].self, from: Data(contentsOf: file))) ?? []
    }

    public func add(_ note: Note) {
        waiting.append(note)
        save()
    }

    // The oldest notes still waiting, up to `limit`. They stay in the box until sent(_:) is called.
    public func nextBatch(limit: Int = 50) -> [Note] {
        Array(waiting.prefix(limit))
    }

    // The upload said these arrived.
    public func sent(_ batch: [Note]) {
        let arrived = Set(batch.map(\.id))
        waiting.removeAll { arrived.contains($0.id) }
        save()
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(waiting).write(to: file, options: .atomic)
    }
}
