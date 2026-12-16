import Foundation
import Testing
@testable import Logging

@Suite("Logging")
struct LoggingTests {
    @Test("no signal in the garage: the upload fails, and after the app reopens all 3 notes are still on the phone")
    func noSignalKeepsNotes() {
        let folder = freshFolder()
        let box = NoteBox(folder: folder)
        box.add(Note(name: "tab switched"))
        box.add(Note(name: "record pressed"))
        box.add(Note(name: "stop pressed"))

        let batch = box.nextBatch()
        // The upload failed, so sent(_:) is never called.

        let reopened = NoteBox(folder: folder)
        #expect(reopened.waiting.count == 3)
        #expect(reopened.nextBatch().map(\.id) == batch.map(\.id))
    }

    @Test("signal comes back: 50 waiting notes go up once, then the phone holds none and has nothing left to send")
    func signalBackSendsOnce() {
        let folder = freshFolder()
        let box = NoteBox(folder: folder)
        for number in 1...50 { box.add(Note(name: "shot \(number)")) }

        let batch = box.nextBatch()
        box.sent(batch)

        #expect(batch.count == 50)
        #expect(Set(batch.map(\.id)).count == 50)
        #expect(box.nextBatch().isEmpty)
        #expect(NoteBox(folder: folder).waiting.isEmpty)
    }

    @Test("same phone, same code: closing and reopening the app keeps the phone's random code")
    func samePhoneSameCode() {
        let folder = freshFolder()

        let first = PhoneCode.code(in: folder)
        let afterReopen = PhoneCode.code(in: folder)

        #expect(first == afterReopen)
        #expect(PhoneCode.code(in: freshFolder()) != first)
    }

    @Test("a shot dropped because 2 camera frames were skipped still gets a note saying why")
    func droppedShotSaysWhy() {
        let note = Note.shot(mph: 54.3, kept: true, framesLost: 2, capped: false)

        #expect(note.name == "shot")
        #expect(note.details["said out loud"] == "no")
        #expect(note.details["why not"] == "frames skipped: 2")
    }

    @Test("every 30 seconds: with notes waiting, nothing goes at 29 seconds and one pile goes at 30")
    @MainActor
    func sendsEvery30Seconds() {
        let start = Date.now
        let box = NoteBox(folder: freshFolder())
        box.add(Note(name: "tab switched"))
        var piles: [[Note]] = []
        let sender = NoteSender(box: box, start: start) { pile, done in
            piles.append(pile)
            done(true)
        }

        sender.tick(now: start + 29)
        #expect(piles.isEmpty)

        sender.tick(now: start + 30)
        #expect(piles.count == 1)
    }

    @Test("app closes 10 seconds after the last send: the waiting notes go right away")
    @MainActor
    func sendsWhenAppCloses() {
        let start = Date.now
        let box = NoteBox(folder: freshFolder())
        box.add(Note(name: "record pressed"))
        var piles: [[Note]] = []
        let sender = NoteSender(box: box, start: start) { pile, done in
            piles.append(pile)
            done(true)
        }
        sender.tick(now: start + 30)
        box.add(Note(name: "stop pressed"))

        sender.appClosing(now: start + 40)

        #expect(piles.count == 2)
        #expect(piles.last?.map(\.name) == ["stop pressed"])
        #expect(box.waiting.isEmpty)
    }

    @Test("a big pile: 120 waiting notes go out as 50, then 50, then 20")
    @MainActor
    func bigPileGoesInFifties() {
        let start = Date.now
        let box = NoteBox(folder: freshFolder())
        for number in 1...120 { box.add(Note(name: "shot \(number)")) }
        var piles: [[Note]] = []
        let sender = NoteSender(box: box, start: start) { pile, done in
            piles.append(pile)
            done(true)
        }

        sender.tick(now: start + 30)

        #expect(piles.map(\.count) == [50, 50, 20])
        #expect(box.waiting.isEmpty)
    }

    @Test("no signal: the send fails, the notes stay, and the next try sends those same notes again")
    @MainActor
    func failedSendTriesAgain() {
        let start = Date.now
        let box = NoteBox(folder: freshFolder())
        box.add(Note(name: "tab switched"))
        box.add(Note(name: "record pressed"))
        var piles: [[Note]] = []
        var signal = [false, true]  // no signal on the first try, back on the second
        let sender = NoteSender(box: box, start: start) { pile, done in
            piles.append(pile)
            done(signal.removeFirst())
        }

        sender.tick(now: start + 30)
        #expect(box.waiting.count == 2)

        sender.tick(now: start + 60)
        #expect(piles.count == 2)
        #expect(piles[1].map(\.id) == piles[0].map(\.id))
        #expect(box.waiting.isEmpty)
    }

    @Test("nothing to send: with no notes waiting, nothing is sent, saving battery and data")
    @MainActor
    func nothingWaitingSendsNothing() {
        let start = Date.now
        var sends = 0
        let sender = NoteSender(box: NoteBox(folder: freshFolder()), start: start) { _, done in
            sends += 1
            done(true)
        }

        sender.tick(now: start + 30)
        sender.appClosing(now: start + 40)

        #expect(sends == 0)
    }

    private func freshFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "logging-tests-\(UUID().uuidString)")
    }
}
