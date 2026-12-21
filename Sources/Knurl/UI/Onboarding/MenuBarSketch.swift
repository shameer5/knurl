import SwiftUI

/// A drawing of the screen's top-right corner with Knurl's menu open, so the icon is easy to find later.
/// The rows repeat what `StatusMenu` builds; keep the two in step.
struct MenuBarSketch: View {
    var body: some View {
        let frame = RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
        VStack(alignment: .menuLeading, spacing: Theme.Space.xs + 2) {
            HStack(spacing: Theme.Space.l) {
                Spacer(minLength: 0)
                // As in the real menu bar, where the icon takes the bar's own colour.
                KnurlGlyph()
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(width: 32, height: 20)
                    .background(Theme.Palette.hairline, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                    .alignmentGuide(.menuLeading) { $0[.leading] }
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Image(systemName: "switch.2")
                Text("9:41").font(Theme.Typeface.smallReadout)
            }
            .font(Theme.Typeface.body)
            .foregroundStyle(Theme.Palette.textSecondary)
            .padding(.horizontal, Theme.Space.m)
            .frame(height: 28)
            .background(Theme.Palette.surfaceRaised)
            .overlay(alignment: .bottom) { Theme.Palette.hairline.frame(height: 1) }

            menu.alignmentGuide(.menuLeading) { $0[.leading] }
            Spacer(minLength: 0)
        }
        .frame(height: 200)
        .background(Theme.Palette.surface)
        .clipShape(frame)
        .overlay(frame.strokeBorder(Theme.Palette.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The Knurl icon in the menu bar, with its menu open on Settings")
    }

    private var menu: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
        return VStack(spacing: 0) {
            row("Enabled", checked: true)
            separator
            row("Settings…", keys: "⌘,", highlighted: true)
            row("Welcome Tour")
            separator
            row("Quit Knurl", keys: "⌘Q")
        }
        .padding(Theme.Space.xs)
        .frame(width: 176)
        .menuSurface(in: shape)
    }

    private func row(_ title: String, keys: String = "", checked: Bool = false, highlighted: Bool = false) -> some View {
        HStack(spacing: Theme.Space.xs + 2) {
            Image(systemName: "checkmark")
                .font(Theme.Typeface.eyebrow)
                .opacity(checked ? 1 : 0)
                .frame(width: 12)
            Text(title)
            Spacer(minLength: 0)
            Text(keys).foregroundStyle(Theme.Palette.textTertiary)
        }
        .font(Theme.Typeface.body)
        .foregroundStyle(Theme.Palette.textPrimary)
        .padding(.horizontal, Theme.Space.xs + 2)
        .frame(height: 24)
        .background(highlighted ? Theme.Palette.hairline : .clear,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
    }

    private var separator: some View {
        Theme.Palette.hairline
            .frame(height: 1)
            .padding(.horizontal, Theme.Space.xs + 2)
            .padding(.vertical, Theme.Space.xs)
    }
}

/// The menu bar icon redrawn as a shape: a trackpad outline with its right edge filled in.
private struct KnurlGlyph: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3.7, style: .continuous)
            .strokeBorder(lineWidth: 1.4)
            .frame(width: 16.4, height: 12.4)
            .overlay(alignment: .trailing) {
                Capsule().frame(width: 2.3, height: 6.6).padding(.trailing, 2.9)
            }
    }
}

private extension HorizontalAlignment {
    /// Lines the menu up under the icon it drops from.
    enum MenuLeading: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.leading] }
    }

    static let menuLeading = HorizontalAlignment(MenuLeading.self)
}
