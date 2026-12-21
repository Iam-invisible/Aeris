import BrowserCore
import SwiftUI

/// A page with a photo, seen half through a filter: the picture for filters. A line sweeps across while it's live;
/// on the product page you drag it yourself (`split`).
struct ModFilterPage: View {
    let id: String
    /// How much of the page is still unfiltered, from the left (0–1).
    let split: CGFloat
    /// In the spotlight: the photo fills the banner, with the page's text (only for Quick dark, which is about pages)
    /// kept clear of the words on the left.
    var isBanner = false

    var body: some View {
        GeometryReader { proxy in
            let edge = proxy.size.width * min(max(split, 0), 1)
            ZStack(alignment: .topLeading) {
                picture(.whole)
                filtered
                    .mask(alignment: .trailing) { Rectangle().frame(width: max(proxy.size.width - edge, 0)) }
                Rectangle().fill(.white)
                    .frame(width: 2)
                    .shadow(color: .black.opacity(0.35), radius: 3)
                    .offset(x: edge - 1)
            }
            .compositingGroup()
            .clipped()
        }
    }

    @ViewBuilder
    private var filtered: some View {
        if id == "filter.quickDark" {
            // Like the real one: the page flips, photos are flipped back.
            ZStack {
                picture(.page).modifier(FilterLook(id: id))
                picture(.photo)
            }
        } else {
            picture(.whole).modifier(FilterLook(id: id))
        }
    }

    private func picture(_ part: FilterPicture.Part) -> some View {
        FilterPicture(part: part, photoShare: isBanner && id != "filter.quickDark" ? 1 : 0.7, textInset: isBanner ? 0.5 : 0.06)
    }
}

/// A lake in the evening with two lines of text under it, in colors a filter has something to do with.
private struct FilterPicture: View {
    enum Part { case whole, page, photo }
    let part: Part
    /// How much of the height the photo takes, and where the text starts (a share of the width).
    let photoShare: CGFloat
    let textInset: CGFloat

    var body: some View {
        Canvas { context, size in
            let photo = CGRect(x: 0, y: 0, width: size.width, height: size.height * photoShare)
            if part != .photo { page(context, size, below: photo.maxY) }
            if part != .page { landscape(context, photo) }
        }
    }

    private func page(_ context: GraphicsContext, _ size: CGSize, below top: CGFloat) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
        guard top < size.height else { return }
        let room = size.height - top, bar = room * 0.13
        for (i, width) in [0.52, 0.86, 0.7].enumerated() {
            let y = top + room * (0.2 + 0.25 * Double(i))
            let rect = CGRect(x: size.width * textInset, y: y, width: size.width * (0.94 - textInset) * width, height: i == 0 ? bar * 1.25 : bar)
            context.fill(Path(roundedRect: rect, cornerRadius: bar), with: .color(.black.opacity(i == 0 ? 0.75 : 0.28)))
        }
    }

    private func landscape(_ context: GraphicsContext, _ r: CGRect) {
        var c = context
        c.clip(to: Path(r))
        func color(_ red: Double, _ green: Double, _ blue: Double) -> Color { Color(red: red, green: green, blue: blue) }
        c.fill(Path(r), with: .linearGradient(Gradient(colors: [color(0.45, 0.66, 0.83), color(0.82, 0.86, 0.84), color(0.97, 0.84, 0.66)]),
                                              startPoint: .zero, endPoint: CGPoint(x: 0, y: r.height * 0.66)))
        let sun = r.height * 0.13
        c.fill(Path(ellipseIn: CGRect(x: r.width * 0.62, y: r.height * 0.28, width: sun * 2, height: sun * 2)), with: .color(color(0.98, 0.76, 0.42)))
        let span = Double(r.width / max(r.height, 1))
        func hills(_ base: Double, _ swing: Double, _ speed: Double, _ shift: Double, _ fill: Color) {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: r.height))
            for step in 0...80 {
                let x = Double(step) / 80
                let y = base - swing * abs(sin(x * span * speed + shift)) - swing * 0.25 * sin(x * span * speed * 2.7 + shift)
                path.addLine(to: CGPoint(x: x * r.width, y: y * r.height))
            }
            path.addLine(to: CGPoint(x: r.width, y: r.height))
            c.fill(path, with: .color(fill))
        }
        hills(0.7, 0.26, 1.5, 0.5, color(0.47, 0.57, 0.67))
        hills(0.72, 0.15, 2.1, 1.6, color(0.36, 0.52, 0.45))
        // The lake, with the sun on it.
        c.fill(Path(CGRect(x: 0, y: r.height * 0.7, width: r.width, height: r.height * 0.3)), with: .color(color(0.42, 0.62, 0.72)))
        for i in 0..<4 {
            let w = sun * (2.2 - Double(i) * 0.4)
            c.fill(Path(roundedRect: CGRect(x: r.width * 0.62 + sun - w / 2, y: r.height * (0.735 + 0.055 * Double(i)), width: w, height: r.height * 0.018), cornerRadius: 4),
                   with: .color(color(0.99, 0.85, 0.6).opacity(0.85)))
        }
        // Flowers on the near bank: the color a gray filter takes away.
        hills(0.99, 0.08, 2.6, 0.2, color(0.25, 0.42, 0.3))
        for i in 0..<Int(r.width / 9) {
            let x = sceneScatter(i, 21) * r.width, y = r.height * (0.91 + 0.08 * sceneScatter(i, 22)), d = r.height * 0.024
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
                   with: .color([color(0.9, 0.36, 0.36), color(0.98, 0.8, 0.36), color(0.95, 0.95, 0.92)][i % 3]))
        }
    }
}
