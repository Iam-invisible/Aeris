import BrowserCore
import DesignSystem
import SwiftUI

/// A miniature of Spotify's web player in a Spicetify color scheme: the dark frame, the library and main panels,
/// a card, lines of text and the player bar with its play button. The store's tile and preview for Spotify themes,
/// where color is the point (as for filters). Styled themes show their touch too: a record, a neon grid, square
/// terminal boxes or floating panels. All still, so a page of tiles costs nothing.
struct SpotifyThemeSample: View {
    let scheme: SpicetifyColorScheme
    var flair: SpotifyThemeFlair = .none

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let gap = w * (flair == .floating ? 0.05 : 0.035)
            let radius = w * (flair == .terminal ? 0 : flair == .floating ? 0.07 : 0.04)
            VStack(spacing: gap) {
                // The top bar: a home dot and the search pill.
                HStack(spacing: gap) {
                    pill(color("main-elevated")).frame(width: h * 0.08)
                    pill(color("main-elevated")).frame(width: w * 0.36, height: h * 0.08)
                    Spacer(minLength: 0)
                }
                .frame(height: h * 0.08)
                HStack(spacing: gap) {
                    // Library: rows of covers and names.
                    VStack(alignment: .leading, spacing: h * 0.035) {
                        ForEach(0..<4, id: \.self) { row in
                            HStack(spacing: w * 0.02) {
                                RoundedRectangle(cornerRadius: radius * 0.4).fill(color(row == 0 ? "button" : "card"))
                                    .frame(width: w * 0.06, height: w * 0.06)
                                pill(color(row == 0 ? "text" : "subtext").opacity(0.8))
                                    .frame(width: w * 0.1, height: h * 0.022)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(gap)
                    .frame(width: w * 0.3)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(panel(radius: radius))
                    // Main view: a heading, two cards and a line of text.
                    VStack(alignment: .leading, spacing: h * 0.035) {
                        heading(w: w, h: h)
                        HStack(spacing: gap) {
                            card(w: w, h: h, radius: radius, highlighted: true)
                            card(w: w, h: h, radius: radius, highlighted: false)
                        }
                        pill(color("subtext")).frame(width: w * 0.34, height: h * 0.022)
                        Spacer(minLength: 0)
                    }
                    .padding(gap)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(panel(radius: radius, scenery: flair == .retrowave))
                }
                playerBar(w: w, h: h, gap: gap, radius: radius)
            }
            .padding([.top, .horizontal], gap)
            .padding(.bottom, flair == .floating ? gap : 0)
            .frame(width: w, height: h)
            .background(color("sidebar"))
            .clipShape(RoundedRectangle(cornerRadius: w * 0.12, style: .continuous))
        }
        .accessibilityHidden(true)
    }

    /// The player bar: a cover (a record for Turntable), the play button and the progress line.
    @ViewBuilder
    private func playerBar(w: CGFloat, h: CGFloat, gap: CGFloat, radius: CGFloat) -> some View {
        let bar = HStack(spacing: gap) {
            if flair == .turntable {
                record().frame(width: h * 0.11, height: h * 0.11).padding(.leading, w * 0.04)
            } else {
                RoundedRectangle(cornerRadius: radius * 0.4).fill(color("card")).frame(width: h * 0.1, height: h * 0.1)
            }
            Spacer(minLength: 0)
            VStack(spacing: h * 0.025) {
                Group {
                    if flair == .terminal { Rectangle().fill(color("button-active")) } else { Circle().fill(color("button-active")) }
                }
                .frame(width: h * 0.075, height: h * 0.075)
                .shadow(color: flair == .retrowave ? color("button") : .clear, radius: h * 0.03)
                ZStack(alignment: .leading) {
                    pill(color("button-disabled")).frame(width: w * 0.36, height: h * 0.015)
                    pill(color("button")).frame(width: w * 0.15, height: h * 0.015)
                }
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: h * 0.1)
        }
        .frame(height: h * 0.14)
        .padding(.horizontal, gap)
        if flair == .floating {
            bar.background(RoundedRectangle(cornerRadius: h * 0.07, style: .continuous).fill(color("main-elevated"))
                .shadow(color: .black.opacity(0.45), radius: h * 0.03, y: h * 0.015))
        } else {
            bar.background(color("player"))
                .overlay(alignment: .top) {
                    if flair == .retrowave { Rectangle().fill(color("button")).frame(height: 1) }
                }
                .padding(.horizontal, -gap)
        }
    }

    /// The main view's heading: chrome-to-neon for Retrowave, a prompt and a cursor for Terminal.
    @ViewBuilder
    private func heading(w: CGFloat, h: CGFloat) -> some View {
        switch flair {
        case .retrowave:
            Capsule()
                .fill(LinearGradient(colors: [.white, color("button-active"), color("button")], startPoint: .top, endPoint: .bottom))
                .frame(width: w * 0.26, height: h * 0.04)
                .shadow(color: color("button").opacity(0.6), radius: h * 0.02)
        case .terminal:
            HStack(spacing: w * 0.012) {
                Rectangle().fill(color("button")).frame(width: w * 0.025, height: h * 0.04)
                Rectangle().fill(color("text")).frame(width: w * 0.2, height: h * 0.04)
                Rectangle().fill(color("button")).frame(width: w * 0.02, height: h * 0.05)
            }
        default:
            Capsule().fill(color("text")).frame(width: w * 0.26, height: h * 0.04)
        }
    }

    /// A panel: the scheme's main color, outlined for Terminal, lifted for Floating, with a sunset and grid for
    /// Retrowave.
    private func panel(radius: CGFloat, scenery: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(color("main"))
            .overlay {
                if scenery { retroScenery.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) }
            }
            .overlay {
                if flair == .terminal { Rectangle().strokeBorder(color("misc"), lineWidth: 1) }
            }
            .shadow(color: flair == .floating ? .black.opacity(0.5) : .clear, radius: 6, y: 3)
    }

    /// A glowing sun sinking into a neon grid floor.
    private var retroScenery: some View {
        Canvas { context, size in
            let horizon = size.height * 0.76
            let sun = CGRect(x: size.width * 0.74, y: horizon - size.width * 0.11, width: size.width * 0.2, height: size.width * 0.2)
            context.fill(Path(ellipseIn: sun), with: .linearGradient(
                Gradient(colors: [color("selected-row"), color("button")]),
                startPoint: CGPoint(x: sun.midX, y: sun.minY), endPoint: CGPoint(x: sun.midX, y: horizon)))
            context.fill(Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)), with: .color(color("main")))
            var grid = Path()
            for i in 0...10 {
                let x = size.width * CGFloat(i) / 10
                grid.move(to: CGPoint(x: size.width / 2 + (x - size.width / 2) * 0.35, y: horizon))
                grid.addLine(to: CGPoint(x: size.width / 2 + (x - size.width / 2) * 1.6, y: size.height))
            }
            for i in 0..<4 {
                let t = pow(CGFloat(i + 1) / 4, 1.8)
                let y = horizon + (size.height - horizon) * t
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            grid.move(to: CGPoint(x: 0, y: horizon))
            grid.addLine(to: CGPoint(x: size.width, y: horizon))
            context.stroke(grid, with: .color(color("button-active").opacity(0.7)), lineWidth: 0.7)
        }
    }

    /// A vinyl record with grooves and a label in the button color.
    private func record() -> some View {
        ZStack {
            Circle().fill(Color(white: 0.1))
            ForEach(1..<4, id: \.self) { ring in
                Circle().strokeBorder(Color(white: 0.32), lineWidth: 0.5).padding(CGFloat(ring) * 2.5)
            }
            Circle().fill(color("button")).scaleEffect(0.38)
            Circle().fill(color("sidebar")).scaleEffect(0.08)
        }
    }

    /// Text lines and pills: capsules, or square blocks for Terminal.
    private func pill(_ style: some ShapeStyle) -> some View {
        RoundedRectangle(cornerRadius: flair == .terminal ? 0 : 1000).fill(style)
    }

    private func card(w: CGFloat, h: CGFloat, radius: CGFloat, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: h * 0.02) {
            RoundedRectangle(cornerRadius: min(radius * 0.5, w * 0.02)).fill(color(highlighted ? "highlight-elevated" : "card"))
                .aspectRatio(1, contentMode: .fit)
                .background {
                    // Turntable's record sliding out of its sleeve.
                    if flair == .turntable && highlighted {
                        record().padding(w * 0.004).offset(x: w * 0.07)
                    }
                }
                .overlay {
                    if flair == .retrowave {
                        RoundedRectangle(cornerRadius: radius * 0.5).strokeBorder(color("button-active").opacity(0.6), lineWidth: 0.7)
                    }
                }
            pill(color("text").opacity(0.85)).frame(height: h * 0.02).padding(.trailing, w * 0.04)
        }
        .padding(w * 0.02)
        .background(RoundedRectangle(cornerRadius: radius * 0.6).fill(color(highlighted && flair != .turntable ? "highlight" : "main")))
        .zIndex(highlighted ? 1 : 0)
        .frame(maxWidth: w * 0.17)
    }

    private func color(_ key: String) -> Color {
        let rgb = scheme.color(key)
        return Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255)
    }
}

/// The touch a styled Spotify theme adds to its preview, beyond its colors.
enum SpotifyThemeFlair {
    case none, turntable, retrowave, terminal, floating
}

extension Mod {
    /// The color scheme a Spotify theme puts on the web player.
    var spotifyScheme: SpicetifyColorScheme? {
        if case .spotifyTheme(let scheme, _) = effect { return scheme }
        return nil
    }

    /// The touch the store's preview shows for one of Wisp's styled Spotify themes.
    var spotifyFlair: SpotifyThemeFlair {
        switch id {
        case "spotify.turntable": .turntable
        case "spotify.retrowave": .retrowave
        case "spotify.terminal": .terminal
        case "spotify.floating": .floating
        default: .none
        }
    }
}

/// Under the Spotify themes: importing a Spicetify theme someone downloaded.
struct SpicetifyImportCard: View {
    /// The name of the theme imported now, if any (importing another replaces it).
    let imported: String?
    let importTheme: () -> Void

    var body: some View {
        WispCard(padding: 16) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 20))
                    .foregroundStyle(WispPalette.ink)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Have a Spicetify theme?")
                        .font(.system(size: 13, weight: .semibold))
                    Text(imported.map { "“\($0)” is imported. Importing another theme replaces it." }
                         ?? "Pick a theme's folder you downloaded. \(Brand.name) uses its color.ini and user.css. Or get one from the Spicetify Marketplace below.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button("Import Theme…", action: importTheme)
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
    }
}
