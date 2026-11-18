// =============================================================================
// SnapshotExporter.swift — DEBUG ONLY: render the dropdown to PNG files.
// =============================================================================
// A menu bar dropdown is hard to screenshot (it closes when you look away).
// When the app runs from Xcode, the scheme sets STATSATTACK_SNAPSHOT_DIR
// (project.yml → schemes → run). A few seconds after launch the app renders
// the dropdown off-screen, with demo and live numbers, in dark and light mode,
// and writes PNGs there (store/screenshots/dev/, git-ignored).
// Used for design review: you, or an AI, can look at every state at once.
// Not compiled into Release builds.
// =============================================================================

#if DEBUG
import AppKit
import SwiftUI

@MainActor
enum SnapshotExporter {
    private static var started = false

    static func runIfRequested(liveStore: StatsStore) {
        guard !started,
              let dir = ProcessInfo.processInfo.environment["STATSATTACK_SNAPSHOT_DIR"],
              !dir.isEmpty else { return }
        started = true
        let folder = URL(fileURLWithPath: dir, isDirectory: true)

        Task { @MainActor in
            // Let the live store collect a few samples so charts have data.
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            var log: [String] = ["StatsAttack snapshots — \(Date())", "folder: \(folder.path)"]
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                print("SnapshotExporter: cannot create \(folder.path): \(error)")
                return
            }

            let demo = StatsStore(demo: true)
            let shots: [(String, AnyView, NSAppearance.Name)] = [
                ("01-demo-overview-dark", AnyView(PopoverView(store: demo, initiallyExpanded: nil)), .darkAqua),
                ("02-demo-overview-light", AnyView(PopoverView(store: demo, initiallyExpanded: nil)), .aqua),
                ("03-demo-cpu-dark", AnyView(PopoverView(store: demo, initiallyExpanded: .cpu)), .darkAqua),
                ("04-demo-memory-dark", AnyView(PopoverView(store: demo, initiallyExpanded: .memory)), .darkAqua),
                ("05-demo-disk-dark", AnyView(PopoverView(store: demo, initiallyExpanded: .disk)), .darkAqua),
                ("06-demo-network-dark", AnyView(PopoverView(store: demo, initiallyExpanded: .network)), .darkAqua),
                ("07-demo-battery-dark", AnyView(PopoverView(store: demo, initiallyExpanded: .battery)), .darkAqua),
                ("08-demo-settings-dark", AnyView(PopoverView(store: demo, initiallyExpanded: nil, showingSettings: true)), .darkAqua),
                ("09-live-overview-dark", AnyView(PopoverView(store: liveStore, initiallyExpanded: nil)), .darkAqua),
                ("10-live-cpu-dark", AnyView(PopoverView(store: liveStore, initiallyExpanded: .cpu)), .darkAqua),
                ("11-menubar-label-dark", AnyView(MenuBarLabel(store: liveStore).padding(.horizontal, 8).padding(.vertical, 4)), .darkAqua),
            ]

            for (name, view, appearance) in shots {
                let file = folder.appendingPathComponent("\(name).png")
                let result = await render(view, appearance: appearance, to: file)
                log.append("\(name): \(result)")
            }
            let logText = log.joined(separator: "\n") + "\n"
            try? logText.write(to: folder.appendingPathComponent("snapshot-log.txt"), atomically: true, encoding: .utf8)
            print("SnapshotExporter: wrote \(shots.count) snapshots to \(folder.path)")
        }
    }

    /// Lays the view out in an off-screen window and draws it into a 2x bitmap.
    private static func render(_ view: AnyView, appearance: NSAppearance.Name, to file: URL) async -> String {
        let dark = appearance == .darkAqua
        let background = dark ? Color(white: 0.15) : Color(white: 0.95)
        let root = view
            .background(background)
            .environment(\.colorScheme, dark ? .dark : .light)

        let host = NSHostingView(rootView: root)
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize          // measure while SwiftUI still reports its size
        guard size.width > 0, size.height > 0 else { return "failed: zero size" }
        host.sizingOptions = []              // then stop it from resizing the window on later updates
        host.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        // Give Charts and layout a moment to settle.
        try? await Task.sleep(nanoseconds: 700_000_000)
        // Fully dismantle the off-screen window afterward. Leaving it alive let
        // live-data updates trigger AppKit layout passes on it, which crashed
        // with an "update constraints" exception in the first version.
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }

        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return "failed: bitmap" }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else { return "failed: png" }
        do {
            try png.write(to: file)
            return "ok \(Int(size.width))x\(Int(size.height))"
        } catch {
            return "failed: \(error.localizedDescription)"
        }
    }
}
#endif
