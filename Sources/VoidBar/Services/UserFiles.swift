import Foundation

/// The small rules shared by the files that hold the user's own words.
enum UserFiles {
    /// Readable by the owner only.
    static func restrict(_ url: URL) {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// Copies a file the app cannot read next to itself, before it is written
    /// over: a stray comma must not cost anybody their snippets.
    @discardableResult
    static func setAside(_ url: URL, now: Date = Date()) -> URL? {
        let stamp = Int(now.timeIntervalSince1970)
        let name = url.deletingPathExtension().lastPathComponent
        let copy = url.deletingLastPathComponent()
            .appendingPathComponent("\(name)-unreadable-\(stamp).\(url.pathExtension)")
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            restrict(copy)
            return copy
        } catch {
            NSLog("VoidBar: cannot set \(url.lastPathComponent) aside: \(error.localizedDescription)")
            return nil
        }
    }
}
