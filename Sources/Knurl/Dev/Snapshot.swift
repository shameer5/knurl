#if DEBUG
import AppKit
import KnurlCore
import SwiftUI

/// Renders views to PNG files without showing a window, so the UI can be reviewed (by people or agents)
/// without screen recording.
///
///     Knurl --snapshot <output-dir> [name-prefix ...] [--light] [--both]
///
/// Limits: window chrome, behind-window blur and shadows that fall outside a view are not captured.
enum Snapshot {
    struct Spec {
        let name: String
        let size: CGSize
        /// Left out of a run of every picture: it shows something that is not Knurl's to publish.
        let onlyWhenNamed: Bool
        let view: () -> AnyView

        init<V: View>(_ name: String, size: CGSize, onlyWhenNamed: Bool = false, @ViewBuilder _ view: @escaping () -> V) {
            self.name = name
            self.size = size
            self.onlyWhenNamed = onlyWhenNamed
            self.view = { AnyView(view()) }
        }
    }

    /// True while rendering. Views can check it to skip entrance animations and show their settled state.
    private(set) static var isRendering = false

    /// Does `draw` as a render does. A picture made off screen leaves glass out, and with it all that stands on it, so
    /// the self-test draws what it measures on the stand-in for glass, like any render.
    static func rendering<Drawn>(_ draw: () -> Drawn) -> Drawn {
        let before = isRendering
        isRendering = true
        defer { isRendering = before }
        return draw()
    }

    static var all: [Spec] {
        HUD.snapshots + trackpad + SettingsRootView.snapshots + OnboardingRootView.snapshots
            + DebugConsoleView.snapshots + PadStyleSheet.snapshots + ReadmeShots.snapshots
    }

    /// The pictures of `specs` that a run draws: those whose name begins with one of `prefixes`, and with none given
    /// all but the ones that are drawn only when named.
    static func chosen(from specs: [Spec], _ prefixes: [String]) -> [Spec] {
        specs.filter { spec in prefixes.isEmpty ? !spec.onlyWhenNamed : prefixes.contains(where: { spec.name.hasPrefix($0) }) }
    }

    private static var trackpad: [Spec] {
        [Spec("trackpad", size: CGSize(width: 420, height: 290)) {
            TrackpadView(settings: .init(),
                         touches: [RawTouch(id: 1, state: 4, x: 0.62, y: 0.4, size: 1, majorAxisMM: 9, minorAxisMM: 7)],
                         slide: .init(edge: .right, target: .volume, level: 0.6),
                         showsInactiveZones: true)
                .padding(30)
                .background(Theme.Palette.background)
        }, Spec("menu-bar-icon", size: CGSize(width: 300, height: 150)) {
            // The real menu bar icon, eight times its size, without and with the dot for a newer version.
            // Both sit in a box the size of the larger picture, as both sit in the middle of the same button.
            let size = StatusMenu.icon(dot: true).size
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { dot in
                    Image(nsImage: StatusMenu.icon(dot: dot))
                        .renderingMode(.template)
                        .frame(width: size.width, height: size.height)
                        .scaleEffect(6)
                        .frame(width: 150, height: 150)
                }
            }
            .foregroundStyle(Theme.Palette.textPrimary)
            .background(Theme.Palette.background)
        }]
    }

    static func run(_ arguments: [String]) -> Int32 {
        // Before the list of pictures is made: some of the views in it build a menu, and a menu needs the app.
        _ = NSApplication.shared
        let flags = arguments.filter { $0.hasPrefix("--") }
        let plain = arguments.filter { !$0.hasPrefix("--") }
        guard let directory = plain.first else {
            print("usage: Knurl --snapshot <output-dir> [name-prefix ...] [--light] [--both]")
            print("available: " + all.map(\.name).joined(separator: ", "))
            return 2
        }
        let prefixes = plain.dropFirst()
        let appearances: [Bool] = flags.contains("--both") ? [true, false] : [!flags.contains("--light")]
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        isRendering = true
        // A view may tick when it sees a gesture; nothing here was made by a finger.
        Haptics.enabled = false
        var written = 0
        for spec in chosen(from: all, Array(prefixes)) {
            for dark in appearances {
                let suffix = appearances.count > 1 || !dark ? (dark ? "-dark" : "-light") : ""
                let file = output.appendingPathComponent(spec.name + suffix + ".png")
                if render(spec, dark: dark, to: file) {
                    print("wrote \(file.path)")
                    written += 1
                } else {
                    print("FAILED \(spec.name)")
                }
            }
        }
        if written == 0 { print("nothing matched; available: " + all.map(\.name).joined(separator: ", ")) }
        return written > 0 ? 0 : 1
    }

    private static func render(_ spec: Spec, dark: Bool, to file: URL) -> Bool {
        guard let png = bitmap(of: spec.view(), size: spec.size, dark: dark)?.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: file)) != nil
    }

    /// A view as it is drawn, with no window shown. The self-test measures such a picture too.
    static func bitmap(of view: some View, size: CGSize, dark: Bool) -> NSBitmapImageRep? {
        let frame = NSRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: view
            .frame(width: size.width, height: size.height)
            .background(Theme.Palette.background)
            .environment(\.colorScheme, dark ? .dark : .light))
        host.frame = frame
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // Let SwiftUI finish its first layout, onAppear work and symbol loading.
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }
}
#endif
