import Foundation

/*
This class's only job is: decide when the waiting notes go to Supabase and how many at a time. It tries every 30 seconds
and when the app closes, in piles of up to 50, one pile at a time. A pile leaves the phone only when `send` says it arrived;
otherwise it waits for the next try. `send` does the actual sending.
*/
@MainActor
public final class NoteSender {
    public typealias Send = @MainActor (_ pile: [Note], _ done: @escaping @MainActor (_ arrived: Bool) -> Void) -> Void

    private let box: NoteBox
    private let every: TimeInterval
    private let send: Send
    private var lastTry: Date
    private var sending = false

    public init(box: NoteBox, every: TimeInterval = 30, start: Date = .now, send: @escaping Send) {
        self.box = box
        self.every = every
        self.send = send
        lastTry = start
    }

    public func tick(now: Date = .now) {
        guard now.timeIntervalSince(lastTry) >= every else { return }
        sendWaiting(now)
    }

    public func appClosing(now: Date = .now) {
        sendWaiting(now)
    }

    // After a pile arrives, the next one goes straight away, until none are left or one fails.
    private func sendWaiting(_ now: Date) {
        guard !sending else { return }
        let pile = box.nextBatch()
        guard !pile.isEmpty else { return }
        lastTry = now
        sending = true
        send(pile) { [weak self] arrived in
            guard let self else { return }
            sending = false
            guard arrived else { return }
            box.sent(pile)
            sendWaiting(now)
        }
    }
}
