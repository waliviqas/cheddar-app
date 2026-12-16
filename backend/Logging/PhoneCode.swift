import Foundation

/*
This file's only job is: give this phone one random code, made the first time and kept after that, so its notes can be
followed without a name or email.
*/
public enum PhoneCode {
    public static func code(in folder: URL) -> String {
        let file = folder.appending(path: "phone-code.txt")
        if let saved = try? String(contentsOf: file, encoding: .utf8), !saved.isEmpty { return saved }
        let code = UUID().uuidString
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? code.write(to: file, atomically: true, encoding: .utf8)
        return code
    }
}
