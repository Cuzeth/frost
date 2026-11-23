#!/usr/bin/env swift
// Draws the picture behind the icons in the disk image's window: Frost's mark
// and name, a line saying what it is, the headline, an arrow from the app to
// Applications, and a pill behind each icon's name.
//
//   swift scripts/dmg/draw-background.swift
//
// writes background.png and background@2x.png next to this script, in the
// system font and the colors of assets/banner.svg. settings.py puts the icons
// where this draws around them: `appIcon` and `applicationsIcon` here are its
// `icon_locations`.
//
// Finder draws the picture from the top left of the window's content, a
// point to a pixel of background.png, and never scales it. It draws each
// icon's name over the picture in the appearance's own text color, so the
// pills are a color that black and white both read on.

import AppKit
import CoreText

// MARK: - Layout, in points from the picture's top left

/// The picture: as wide as the window, and taller than its content
/// (settings.py's window, less the title bar), so a shorter title bar
/// shows more background rather than white.
let canvas = CGSize(width: 660, height: 420)

/// The left and right margins.
let margin: CGFloat = 44

/// The centers of the two icons, 128 points each.
let appIcon = CGPoint(x: 180, y: 240)
let applicationsIcon = CGPoint(x: 480, y: 240)

/// How far below an icon's center Finder centers its name, at 13 points.
let nameOffset: CGFloat = 84

// MARK: - Colors, from assets/banner.svg

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// The night sky, top to bottom.
let skyTop = color(0x0A1524)
let skyMiddle = color(0x0D2033)
let skyBottom = color(0x12314E)
/// The glows behind the app and in the top right corner.
let glow = color(0x57A9E8)
let paleGlow = color(0x7FD0FF)
/// The headline's ice, top to bottom.
let iceTop = color(0xF4FAFF)
let iceMiddle = color(0xCBE6FA)
let iceBottom = color(0x8FC3EC)
/// The mark and the name.
let snow = color(0xEDF7FF)
let markGlow = color(0x7CC4FF)
let quietInk = color(0x7FA8C9)
/// The ghost flakes and the sparkles.
let rime = color(0xBFE3FF)
let sparkle = color(0xDFF1FF)
/// The pills: 4.6:1 against both black and white names.
let pill = color(0x4A78AC)

// MARK: - Text

/// A line of text, set with `tracking` (in ems) between its characters.
struct Line {
    let line: CTLine
    /// The ink's left and right edges, from the line's origin.
    let inkLeft: CGFloat
    let inkRight: CGFloat

    init(_ text: String, font: NSFont, color: NSColor, tracking: CGFloat = 0) {
        let string = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .kern: tracking * font.pointSize,
        ])
        line = CTLineCreateWithAttributedString(string)
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        inkLeft = ink.minX
        inkRight = ink.maxX
    }

    var inkWidth: CGFloat { inkRight - inkLeft }

    /// Draws the line with its ink's left edge at `x`, on `baseline`.
    func draw(x: CGFloat, baseline: CGFloat) {
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        // The context is flipped; text is drawn upright from its baseline.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: x - inkLeft, y: baseline)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// Draws the line like `draw(x:baseline:)`, filled with `gradient` from
    /// the top of its capitals to its baseline.
    func draw(x: CGFloat, baseline: CGFloat, capHeight: CGFloat, gradient: NSGradient) {
        let context = NSGraphicsContext.current!.cgContext
        context.saveGState()
        // The glyphs' outlines, placed on the line and turned upright, as the
        // clip the gradient fills.
        let outlines = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let font = attributes[kCTFontAttributeName] as! CTFont
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for (glyph, position) in zip(glyphs, positions) {
                guard let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
                let place = CGAffineTransform(translationX: x - inkLeft + position.x, y: baseline - position.y)
                    .scaledBy(x: 1, y: -1)
                outlines.addPath(outline, transform: place)
            }
        }
        context.addPath(outlines)
        context.clip()
        gradient.draw(
            from: CGPoint(x: 0, y: baseline - capHeight),
            to: CGPoint(x: 0, y: baseline + capHeight * 0.25),
            options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation]
        )
        context.restoreGState()
    }
}

// MARK: - The pieces

/// Strokes `path`, drawn in a 1-unit space, at `center` and `scale`, turned
/// by each of `angles` (in degrees).
func stroke(_ path: CGPath, at center: CGPoint, scale: CGFloat, angles: [CGFloat], width: CGFloat, color: NSColor, blur: CGFloat = 0) {
    let context = NSGraphicsContext.current!.cgContext
    context.saveGState()
    if blur > 0 {
        context.setShadow(offset: .zero, blur: blur, color: color.cgColor)
    }
    context.translateBy(x: center.x, y: center.y)
    context.scaleBy(x: scale, y: scale)
    context.setStrokeColor(color.cgColor)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    let all = CGMutablePath()
    for angle in angles {
        all.addPath(path, transform: CGAffineTransform(rotationAngle: angle * .pi / 180))
    }
    context.addPath(all)
    context.strokePath()
    context.restoreGState()
}

/// One arm of the banner's snowflake; six turned copies make the flake.
let arm: CGPath = {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: -7)); path.addLine(to: CGPoint(x: 0, y: -44))
    path.move(to: CGPoint(x: 0, y: -24)); path.addLine(to: CGPoint(x: -10, y: -33))
    path.move(to: CGPoint(x: 0, y: -24)); path.addLine(to: CGPoint(x: 10, y: -33))
    path.move(to: CGPoint(x: 0, y: -36)); path.addLine(to: CGPoint(x: -8, y: -44))
    path.move(to: CGPoint(x: 0, y: -36)); path.addLine(to: CGPoint(x: 8, y: -44))
    return path
}()
let flakeAngles: [CGFloat] = [0, 60, 120, 180, 240, 300]

/// One of the banner's Touch ID corner brackets; four turned copies make the
/// frame.
let bracket: CGPath = {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: -28, y: -58))
    path.addLine(to: CGPoint(x: -42, y: -58))
    path.addQuadCurve(to: CGPoint(x: -58, y: -42), control: CGPoint(x: -58, y: -58))
    path.addLine(to: CGPoint(x: -58, y: -28))
    return path
}()

/// The banner's mark, a snowflake in Touch ID brackets, `height` points tall
/// around `center`.
func drawMark(center: CGPoint, height: CGFloat) {
    // The mark's ink spans 124 units, its strokes included.
    let scale = height / 124
    for (shade, blur) in [(markGlow.withAlphaComponent(0.6), CGFloat(4)), (snow, 0)] {
        stroke(bracket, at: center, scale: scale, angles: [0, 90, 180, 270], width: 8, color: shade, blur: blur)
        stroke(arm, at: center, scale: scale, angles: flakeAngles, width: 7, color: shade, blur: blur)
    }
}

/// The banner's four-point sparkle, `size` points across.
func drawSparkle(center: CGPoint, size: CGFloat, alpha: CGFloat) {
    let context = NSGraphicsContext.current!.cgContext
    context.saveGState()
    context.translateBy(x: center.x, y: center.y)
    context.scaleBy(x: size / 14, y: size / 14)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: -7))
    path.addCurve(to: CGPoint(x: 7, y: 0), control1: CGPoint(x: 1, y: -2), control2: CGPoint(x: 2, y: -1))
    path.addCurve(to: CGPoint(x: 0, y: 7), control1: CGPoint(x: 2, y: 1), control2: CGPoint(x: 1, y: 2))
    path.addCurve(to: CGPoint(x: -7, y: 0), control1: CGPoint(x: -1, y: 2), control2: CGPoint(x: -2, y: 1))
    path.addCurve(to: CGPoint(x: 0, y: -7), control1: CGPoint(x: -2, y: -1), control2: CGPoint(x: -1, y: -2))
    context.addPath(path)
    context.setFillColor(sparkle.withAlphaComponent(alpha).cgColor)
    context.fillPath()
    context.restoreGState()
}

/// The arrow from the app to Applications: a line of ice with a sparkle
/// where it starts.
func drawArrow(from start: CGFloat, to end: CGFloat, y: CGFloat) {
    let context = NSGraphicsContext.current!.cgContext
    let head: CGFloat = 13
    context.saveGState()
    context.setShadow(offset: .zero, blur: 10, color: markGlow.withAlphaComponent(0.5).cgColor)
    context.setStrokeColor(iceMiddle.cgColor)
    context.setLineWidth(5)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.move(to: CGPoint(x: start + 14, y: y))
    context.addLine(to: CGPoint(x: end, y: y))
    context.move(to: CGPoint(x: end - head, y: y - head))
    context.addLine(to: CGPoint(x: end, y: y))
    context.addLine(to: CGPoint(x: end - head, y: y + head))
    context.strokePath()
    context.restoreGState()
    drawSparkle(center: CGPoint(x: start, y: y), size: 18, alpha: 1)
}

/// The pill behind an icon's name.
func drawPill(under icon: CGPoint) {
    let size = CGSize(width: 118, height: 26)
    let rect = CGRect(x: icon.x - size.width / 2, y: icon.y + nameOffset - size.height / 2, width: size.width, height: size.height)
    pill.setFill()
    NSBezierPath(roundedRect: rect, xRadius: size.height / 2, yRadius: size.height / 2).fill()
}

/// A soft round glow of `color` around `center`.
func drawGlow(_ color: NSColor, alpha: CGFloat, center: CGPoint, radius: CGFloat) {
    let gradient = NSGradient(colors: [color.withAlphaComponent(alpha), color.withAlphaComponent(0)])!
    gradient.draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
}

func drawBackground() {
    let bounds = CGRect(origin: .zero, size: canvas)
    // The context is flipped, so the gradient runs top to bottom at 90°.
    NSGradient(colors: [skyTop, skyMiddle, skyBottom], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
        .draw(in: bounds, angle: 90)
    drawGlow(glow, alpha: 0.22, center: appIcon, radius: 260)
    drawGlow(paleGlow, alpha: 0.14, center: CGPoint(x: canvas.width - 60, y: 30), radius: 300)

    // Ghost flakes and sparkles, clear of the text and the icons.
    stroke(arm, at: CGPoint(x: 612, y: 372), scale: 1.5, angles: flakeAngles, width: 3, color: rime.withAlphaComponent(0.08))
    stroke(arm, at: CGPoint(x: 24, y: 400), scale: 1.1, angles: flakeAngles, width: 3.4, color: rime.withAlphaComponent(0.07))
    drawSparkle(center: CGPoint(x: 600, y: 44), size: 15, alpha: 0.7)
    drawSparkle(center: CGPoint(x: 330, y: 340), size: 10, alpha: 0.45)
    drawSparkle(center: CGPoint(x: 590, y: 196), size: 9, alpha: 0.4)

    // The mark, the name, and what Frost is, on one line.
    let name = Line("Frost", font: .systemFont(ofSize: 17, weight: .bold), color: snow, tracking: 0.01)
    let what = Line("AN INPUT LOCKER FOR THE MAC", font: .monospacedSystemFont(ofSize: 10.5, weight: .medium), color: quietInk, tracking: 0.12)
    let nameBaseline: CGFloat = 54
    let markHeight: CGFloat = 24
    drawMark(center: CGPoint(x: margin + markHeight / 2, y: nameBaseline - 6), height: markHeight)
    let nameX = margin + markHeight + 10
    name.draw(x: nameX, baseline: nameBaseline)
    what.draw(x: nameX + name.inkWidth + 16, baseline: nameBaseline - 0.5)

    // The headline, banner's tagline, sized to run from margin to margin, in
    // the wordmark's ice.
    let headlineText = "Lock input, not the screen."
    let measured = Line(headlineText, font: .systemFont(ofSize: 100, weight: .heavy), color: snow, tracking: -0.03)
    let headlineSize = 100 * (canvas.width - margin * 2) / measured.inkWidth
    let headlineFont = NSFont.systemFont(ofSize: headlineSize, weight: .heavy)
    let headline = Line(headlineText, font: headlineFont, color: snow, tracking: -0.03)
    let ice = NSGradient(colors: [iceTop, iceMiddle, iceBottom], atLocations: [0, 0.6, 1], colorSpace: .sRGB)!
    headline.draw(x: margin, baseline: 122, capHeight: headlineFont.capHeight, gradient: ice)

    drawArrow(from: appIcon.x + 86, to: applicationsIcon.x - 86, y: appIcon.y)
    drawPill(under: appIcon)
    drawPill(under: applicationsIcon)
}

// MARK: - Writing

let here = URL(fileURLWithPath: #filePath).standardizedFileURL.deletingLastPathComponent()

for scale in [1, 2] {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(canvas.width) * scale,
        pixelsHigh: Int(canvas.height) * scale,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = canvas
    let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    // Top-left origin, as Finder lays the window out.
    context.translateBy(x: 0, y: canvas.height)
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    drawBackground()
    NSGraphicsContext.current = nil

    let name = scale == 1 ? "background.png" : "background@\(scale)x.png"
    let png = (rep.retagging(with: .sRGB) ?? rep).representation(using: .png, properties: [:])!
    try png.write(to: here.appending(path: name))
    print("Wrote scripts/dmg/\(name)")
}
