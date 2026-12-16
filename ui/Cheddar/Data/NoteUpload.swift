import Foundation
import Logging
import Supabase
import UIKit

/*
This file's only job is: put one pile of notes into Supabase's events table, each tagged with this phone's random code and
what phone it is. A note Supabase already has is skipped, so a pile sent twice never jams the sending. The table only lets
the app add rows, so nothing is read back.
*/
@MainActor
enum NoteUpload {
    static let folder = URL.applicationSupportDirectory.appending(path: "Logging")

    // True when the whole pile arrived.
    static func send(_ pile: [Note]) async -> Bool {
        let phone = Phone.this
        do {
            try await supabase.from("events")
                .upsert(pile.map { EventRow($0, phone: phone) }, onConflict: "id", returning: .minimal, ignoreDuplicates: true)
                .execute()
            return true
        } catch {
            return false
        }
    }
}

private struct Phone {
    let code: String, appVersion: String, model: String, iosVersion: String

    @MainActor static let this: Phone = {
        var machine = utsname()
        uname(&machine)
        let model = withUnsafeBytes(of: machine.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }  // like "iPhone15,2"
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        return Phone(code: PhoneCode.code(in: NoteUpload.folder), appVersion: version, model: model,
                     iosVersion: UIDevice.current.systemVersion)
    }()
}

private struct EventRow: Encodable {
    let id: UUID
    let phoneCode: String
    let name: String
    let happenedAt: Date
    let details: [String: String]
    let appVersion: String
    let phoneModel: String
    let iosVersion: String

    init(_ note: Note, phone: Phone) {
        id = note.id
        phoneCode = phone.code
        name = note.name
        happenedAt = note.time
        details = note.details
        appVersion = phone.appVersion
        phoneModel = phone.model
        iosVersion = phone.iosVersion
    }

    enum CodingKeys: String, CodingKey {
        case id, name, details
        case phoneCode = "phone_code"
        case happenedAt = "happened_at"
        case appVersion = "app_version"
        case phoneModel = "phone_model"
        case iosVersion = "ios_version"
    }
}
