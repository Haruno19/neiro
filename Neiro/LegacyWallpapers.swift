import AppKit

/// Cleans up after neiro's earlier wallpaper-based version, which set tinted copies of the
/// wallpaper, one per Space, from ~/Library/Application Support/neiro/wallpapers.
///
/// Each time a Space is shown it puts that Space's original wallpaper back. Once macOS's wallpaper
/// store no longer mentions any copy, it deletes the folder, and from then on it costs a single
/// file-exists check. This file can go once no install of the wallpaper version is left.
@MainActor
enum LegacyWallpapers {
    private static let directory = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Application Support/neiro/wallpapers", isDirectory: true)
    static let store = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store/Index.plist")

    static var isDone: Bool { !FileManager.default.fileExists(atPath: directory.path) }

    static func clean() {
        guard !isDone else { return }
        let data = try? Data(contentsOf: directory.appendingPathComponent("index.plist"))
        let originals = data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [String: String] ?? [:]

        for screen in NSScreen.screens {
            guard let current = NSWorkspace.shared.desktopImageURL(for: screen),
                  current.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path,
                  let source = current.lastPathComponent.split(separator: "-").first,
                  let original = originals[String(source)]
            else { continue }
            let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
            try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: original), for: screen, options: options)
        }

        // The store keeps every Space's wallpaper, its paths stored as plain text.
        if let store = try? Data(contentsOf: store), store.range(of: Data("/neiro/wallpapers/".utf8)) == nil {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
