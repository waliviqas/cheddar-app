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

    private func freshFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "logging-tests-\(UUID().uuidString)")
    }
}
