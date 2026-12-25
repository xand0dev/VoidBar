import AppKit

struct Note: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    var edited: Date
}

/// Scratch notes: somewhere to put a thought down for an hour.
///
/// Deliberately not a notes app. No folders, no formatting, no search — for
/// that there are real editors. This replaces the unsaved buffer people keep
/// in one: a phone number from a call, half a link, a thought to come back to
/// — written fast, then deleted or carried off through the clipboard.
///
/// Everything here is shaped by that shortness of life: notes are created
/// empty and instantly, deleted in one click, and the blank ones sweep
/// themselves out when the tab is left. The file they live in is an
/// implementation detail — unlike the snippets file, nobody is expected to
/// edit it by hand.
@MainActor
final class NoteStore: ObservableObject {
    @Published private(set) var notes: [Note] = []
    /// Which note the editor shows. Lives here rather than in the pane so the
    /// choice survives the pane being unmounted with the panel.
    @Published var selected: Note.ID?

    nonisolated static let file: URL = {
        let fm = FileManager.default
        let folder = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoidBar", isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("notes.json")
    }()
    
    private let url: URL
    private var saveWork: DispatchWorkItem?
    #if DEBUG
    /// Set by `showDemo`: demo notes must never replace the real file.
    fileprivate(set) var showsDemo = false
    #endif

    init(file: URL = NoteStore.file) {
        url = file
        load()
    }

    // MARK: - Editing

    /// A new empty note, selected and ready to type into. Newest on top, and
    /// the order never changes afterwards: a list that reshuffles itself on
    /// every edit loses the reader's place for tidiness nobody asked for.
    func add() {
        let note = Note(id: UUID(), text: "", edited: Date())
        notes.insert(note, at: 0)
        selected = note.id
        scheduleSave()
    }

    func update(_ id: Note.ID, text: String) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].text = text
        notes[index].edited = Date()
        scheduleSave()
    }

    func remove(_ id: Note.ID) {
        notes.removeAll { $0.id == id }
        if selected == id { selected = notes.first?.id }
        scheduleSave()
    }

    /// Called when the user leaves the tab: notes that never got any text
    /// sweep themselves out. They cost one hover to recreate, and a trail of
    /// blank cards is exactly the clutter a scratchpad exists to avoid.
    func leave() {
        notes.removeAll { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let selected, !notes.contains(where: { $0.id == selected }) {
            self.selected = notes.first?.id
        }
        flush()
    }

    // MARK: - Persistence

    private func load() {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            notes = try JSONDecoder().decode([Note].self, from: Data(contentsOf: url))
        } catch {
            // The next save would replace the file; what is in it is kept.
            NSLog("VoidBar: notes.json is not readable: \(error.localizedDescription)")
            UserFiles.setAside(url)
        }
        selected = notes.first?.id
    }

    /// A moment after the typing pauses, not on every keystroke: the text
    /// lives in memory either way, and the file only has to be right by the
    /// time somebody could read it.
    private func scheduleSave() {
        #if DEBUG
        if showsDemo { return }
        #endif
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.flush() }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func flush() {
        #if DEBUG
        if showsDemo { return }
        #endif
        saveWork?.cancel()
        saveWork = nil
        do {
            try JSONEncoder().encode(notes).write(to: url, options: .atomic)
            UserFiles.restrict(url)
        } catch {
            NSLog("VoidBar: cannot write notes.json: \(error.localizedDescription)")
        }
    }
}

#if DEBUG
extension NoteStore {
    /// Capture-only: invented notes that are never written to disk. See
    /// `DemoCapture`; nothing in a normal launch reaches this.
    func showDemo(_ texts: [String]) {
        showsDemo = true
        notes = texts.enumerated().map { index, text in
            Note(id: UUID(), text: text, edited: Date().addingTimeInterval(-Double(index) * 3600))
        }
        selected = notes.first?.id
    }
}
#endif
