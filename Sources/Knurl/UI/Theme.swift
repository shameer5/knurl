import AppKit
import SwiftUI

/// The look, in one place. Expect these values to change as the design is iterated.
///
/// Direction: the Mac's own toolkit carries everything it can. Colours, text styles, controls and group boxes
/// are the system's, the accent is the system's Orange, and what floats or is pressed is Liquid
/// Glass where macOS has it. What is drawn by hand is only what the system has no part for: the trackpad
/// diagram, the small diagrams beside a row, and the tour's display type.
enum Theme {
    enum Palette {
        /// Knurl's accent is orange: the system's own Orange, the one in System Settings › Appearance, taken for
        /// this app alone by `adoptAccent`. Every system control wears it without being tinted one by one, and what
        /// is drawn by hand uses the same colour.
        static let accent = Color.accentColor
        /// Text and glyphs that sit on the accent colour: what the system puts on a selection.
        static let onAccent = Color(nsColor: .alternateSelectedControlTextColor)
        static let background = Color(nsColor: .windowBackgroundColor)
        static let surface = Color(nsColor: .quaternarySystemFill)
        static let surfaceRaised = Color(nsColor: .tertiarySystemFill)
        static let hairline = Color(nsColor: .separatorColor)
        static let textPrimary = Color(nsColor: .labelColor)
        static let textSecondary = Color(nsColor: .secondaryLabelColor)
        static let textTertiary = Color(nsColor: .tertiaryLabelColor)
        static let positive = Color(nsColor: .systemGreen)
        static let warning = Color(nsColor: .systemOrange)
    }

    enum Radius {
        static let small: CGFloat = 6
        static let medium: CGFloat = 10
        static let large: CGFloat = 14
        static let xLarge: CGFloat = 20
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    /// The system's text styles, by what they are used for here.
    enum Typeface {
        /// The tour's name and page titles: display type, larger than any text style, and the only sizes set by hand.
        static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
        static let title = Font.title2.weight(.semibold)
        static let heading = Font.headline
        static let body = Font.body
        static let caption = Font.subheadline.weight(.medium)
        /// A small mark, such as the tick in a menu row.
        static let eyebrow = Font.caption.weight(.semibold)
        /// A figure that changes while it is read, in digits that do not shift.
        static let readout = Font.system(.callout, design: .monospaced).weight(.medium)
        static let smallReadout = Font.system(.subheadline, design: .monospaced).weight(.medium)
        /// The developer console's dense tables. Not used in the product.
        static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
            .system(size: size, weight: weight, design: .monospaced)
        }
    }

    enum Motion {
        /// Things appearing and moving.
        static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.82)
        /// Presses, hovers, small state changes.
        static let quick = Animation.easeOut(duration: 0.15)
        /// Large, slow moves such as onboarding pages.
        static let gentle = Animation.spring(response: 0.5, dampingFraction: 0.9)
        static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    }
}

extension Color {
    /// A colour that follows light and dark appearance. Hex is 0xRRGGBB.
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: isDark ? darkAlpha : lightAlpha)
        })
    }
}

extension Theme {
    /// Makes the system's Orange this app's accent, whatever the Mac's own accent is. Call it before the app
    /// object exists. It holds for this run and is saved nowhere, so the Mac's setting is not touched.
    static func adoptAccent() {
        var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleAccentColor"] = 1 // Orange, as System Settings numbers its accents
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    /// Liquid Glass is drawn by the window server, so it only exists in a window on screen.
    /// The snapshot harness draws off screen and gets the older look instead.
    #if DEBUG
    static let glassPad = CommandLine.arguments.contains("--glass-pad")
    #else
    static let glassPad = false
    #endif

    static var hasGlass: Bool {
        guard #available(macOS 26.0, *) else { return false }
        #if DEBUG
        return !Snapshot.isRendering
        #else
        return true
        #endif
    }
}

extension View {
    /// A system button: Liquid Glass on macOS 26, the bordered button before it.
    @ViewBuilder func systemButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *), Theme.hasGlass {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }

    /// Glass buttons that sit together are drawn together, so they catch the light and merge as one.
    @ViewBuilder func glassGroup() -> some View {
        if #available(macOS 26.0, *), Theme.hasGlass { GlassEffectContainer { self } } else { self }
    }

    /// Related things in the box the system draws for a group.
    func systemCard() -> some View {
        GroupBox { padding(Theme.Space.s).frame(maxWidth: .infinity, alignment: .leading) }
    }

    /// The surface of the trackpad drawing: a raised system fill with a hairline. The drawing is content, which is
    /// where Apple's guidelines keep Liquid Glass out, and on glass it read as an empty outline over the dark
    /// pane. `--glass-pad` shows it on glass in the dev build, for comparing.
    ///
    /// `light` lies on the fill, under everything the view draws, and none of it falls past the outline. It is kept out
    /// of both shadows: the fill is nearly clear, so every layer inside one casts its own, and light would cast a grey
    /// smudge.
    @ViewBuilder func padSurface<S: InsettableShape>(in shape: S, @ViewBuilder light: () -> some View = { EmptyView() }) -> some View {
        let light = ZStack(content: light).clipShape(shape)
        if #available(macOS 26.0, *), Theme.hasGlass, Theme.glassPad {
            glassEffect(.regular, in: shape).background { light }
        } else {
            overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
                .background { light }
                .background { shape.fill(Theme.Palette.surfaceRaised).shadow(color: .black.opacity(0.14), radius: 12, y: 6) }
        }
    }

    /// A menu, as the system draws one: glass on macOS 26, a raised fill before it.
    @ViewBuilder func menuSurface<S: InsettableShape>(in shape: S) -> some View {
        if #available(macOS 26.0, *), Theme.hasGlass {
            glassEffect(.regular, in: shape)
        } else {
            background(Theme.Palette.surfaceRaised, in: shape)
                .overlay(shape.strokeBorder(Theme.Palette.hairline))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        }
    }

    /// The surface of something that floats over the desktop: Liquid Glass on macOS 26, the HUD blur before it.
    /// The glass is tinted dark so that white readouts hold up over a bright window.
    @ViewBuilder func hudSurface<S: InsettableShape>(in shape: S) -> some View {
        if #available(macOS 26.0, *), Theme.hasGlass {
            glassEffect(.regular.tint(.black.opacity(0.3)), in: shape)
        } else {
            background {
                ZStack {
                    VisualEffectBackdrop()
                    Color(white: 0.10).opacity(0.9)
                }
                .clipShape(shape)
            }
            // A ring, filled. Stroking a continuous capsule draws a stray line across each of its ends.
            .overlay {
                shape.fill(Color.white.opacity(0.16))
                    .mask { ZStack { Rectangle(); shape.inset(by: 1).blendMode(.destinationOut) }.compositingGroup() }
            }
            .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        }
    }
}

/// Blurs whatever is behind the window. Only used where there is no Liquid Glass.
struct VisualEffectBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
