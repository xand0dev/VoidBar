import AppKit
import Combine

@MainActor
final class TeleprompterStore: ObservableObject {
    @Published var text: String {
        didSet { scheduleSave() }
    }
    @Published var isPlaying = false
    /// Points per frame at 60 frames a second.
    @Published var speed: Double {
        didSet { defaults.set(speed, forKey: Self.speedKey) }
    }

    private static let textKey = "teleprompterText"
    private static let speedKey = "teleprompterSpeed"
    /// Earlier versions stored their placeholder as if it were a script.
    private static let oldPlaceholder = "Paste your script here..."

    private let defaults: UserDefaults
    private var saveWork: DispatchWorkItem?
    #if DEBUG
    /// Set by `showDemo`: the real script is not written over.
    fileprivate(set) var showsDemo = false
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.string(forKey: Self.textKey) ?? ""
        text = saved == Self.oldPlaceholder ? "" : saved
        let savedSpeed = defaults.double(forKey: Self.speedKey)
        speed = savedSpeed > 0 ? savedSpeed : 1
    }

    /// Once the typing pauses, so a crash or a forced restart does not take
    /// the script with it.
    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.flush() }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func flush() {
        saveWork?.cancel()
        saveWork = nil
        #if DEBUG
        if showsDemo { return }
        #endif
        defaults.set(text, forKey: Self.textKey)
    }
}

#if DEBUG
extension TeleprompterStore {
    /// Capture-only: an invented script that is never saved. See `DemoCapture`.
    func showDemo(_ script: String) {
        showsDemo = true
        text = script
    }
}
#endif
