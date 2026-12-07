import Foundation

/// Calls `onChange` when a file changes. Uses kqueue (via DispatchSource), so it costs nothing
/// while idle: no polling, no timers.
///
/// It watches the directory, to catch programs that save by writing a new file and renaming it
/// over the old one, and the file itself, to catch in-place writes.
@MainActor
final class Watcher {
    private let file: URL
    private var directorySource: DispatchSourceFileSystemObject?
    private var fileSource: DispatchSourceFileSystemObject?
    private let onChange: @MainActor () -> Void

    init(_ file: URL, onChange: @escaping @MainActor () -> Void) {
        self.file = file
        self.onChange = onChange
        directorySource = watch(file.deletingLastPathComponent().path, events: .write)
        watchFile()
    }

    private func watchFile() {
        fileSource?.cancel()
        fileSource = watch(file.path, events: [.write, .extend, .delete, .rename])
    }

    private func changed() {
        watchFile() // the file may have been replaced, so follow the new one
        onChange()
    }

    private func watch(_ path: String, events: DispatchSource.FileSystemEvent) -> DispatchSourceFileSystemObject? {
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: events, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.changed() } }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }
}
