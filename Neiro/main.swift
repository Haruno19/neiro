import AppKit

// A first argument that names a command runs the CLI and exits without starting the app.
// No arguments (login, Finder, Xcode's Run) runs the tint. Launch flags such as Xcode's
// `-NSDocumentRevisionsDebugMode YES` start with "-" and are ignored.
let args = Array(CommandLine.arguments.dropFirst())
if let first = args.first, !first.hasPrefix("-") || first == "-h" || first == "--help" {
    exit(CLI.run(args))
}

guard Lock.acquire() else { exit(0) } // already running

Config.ensureFileExists()

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // no Dock icon, no menu bar

// Everything below is event-driven; between events the process sleeps.
let overlay = Overlay(config: Config.load())
let watcher = Watcher(Config.file) { overlay.apply(Config.load()) }

// Displays plugged in or out, resolution changes, menu bar shown or hidden.
NotificationCenter.default.addObserver(
    forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
) { _ in
    MainActor.assumeIsolated { overlay.layout() }
}

// Only while copies from the old wallpaper version remain: restore each Space as it's shown.
LegacyWallpapers.clean()
if !LegacyWallpapers.isDone {
    NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
    ) { _ in
        MainActor.assumeIsolated { LegacyWallpapers.clean() }
    }
}

withExtendedLifetime(watcher) { app.run() }
