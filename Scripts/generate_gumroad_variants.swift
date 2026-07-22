#!/usr/bin/env swift

import AppKit
import Foundation

private let width = 1280
private let height = 720
private let orange = NSColor(calibratedRed: 1.0, green: 0.31, blue: 0.0, alpha: 1.0)
private let ink = NSColor(calibratedWhite: 0.045, alpha: 1.0)
private let paper = NSColor(calibratedRed: 0.965, green: 0.955, blue: 0.925, alpha: 1.0)

private struct Canvas {
    let bitmap: NSBitmapImageRep
    let context: NSGraphicsContext

    init(background: NSColor) {
        bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        bitmap.size = NSSize(width: width, height: height)
        context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        background.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: width, height: height)).fill()
    }

    func finish(to url: URL) throws {
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url)
    }
}

private func drawBrand(number: Int, name: String, dark: Bool) {
    let foreground = dark ? paper : ink
    let label = String(format: "%02d / %@", number, name.uppercased())
    NSAttributedString(
        string: label,
        attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 16, weight: .medium),
            .foregroundColor: foreground.withAlphaComponent(0.58),
            .kern: 1.8,
        ]
    ).draw(at: NSPoint(x: 68, y: 646))

    NSAttributedString(
        string: "Cadence",
        attributes: [
            .font: NSFont.systemFont(ofSize: 82, weight: .semibold),
            .foregroundColor: foreground,
            .kern: -2.8,
        ]
    ).draw(at: NSPoint(x: 62, y: 518))

    NSAttributedString(
        string: "Speak. Release. Done.",
        attributes: [
            .font: NSFont.systemFont(ofSize: 25, weight: .medium),
            .foregroundColor: orange,
            .kern: 0.25,
        ]
    ).draw(at: NSPoint(x: 68, y: 480))
}

private func strokePolyline(
    _ points: [NSPoint], color: NSColor, width: CGFloat, dash: [CGFloat] = []
) {
    guard let first = points.first else { return }
    let path = NSBezierPath()
    path.move(to: first)
    for point in points.dropFirst() { path.line(to: point) }
    path.lineWidth = width
    path.lineJoinStyle = .round
    path.lineCapStyle = .round
    if !dash.isEmpty { path.setLineDash(dash, count: dash.count, phase: 0) }
    color.setStroke()
    path.stroke()
}

private func drawGrid(dark: Bool, origin: NSPoint, size: NSSize, spacing: CGFloat) {
    let color = (dark ? paper : ink).withAlphaComponent(0.09)
    var x = origin.x
    while x <= origin.x + size.width {
        strokePolyline(
            [NSPoint(x: x, y: origin.y), NSPoint(x: x, y: origin.y + size.height)],
            color: color,
            width: 1
        )
        x += spacing
    }
    var y = origin.y
    while y <= origin.y + size.height {
        strokePolyline(
            [NSPoint(x: origin.x, y: y), NSPoint(x: origin.x + size.width, y: y)],
            color: color,
            width: 1
        )
        y += spacing
    }
}

private func circle(center: NSPoint, radius: CGFloat, fill: NSColor? = nil, stroke: NSColor? = nil, width: CGFloat = 1) {
    let rect = NSRect(
        x: center.x - radius,
        y: center.y - radius,
        width: radius * 2,
        height: radius * 2
    )
    let path = NSBezierPath(ovalIn: rect)
    if let fill {
        fill.setFill()
        path.fill()
    }
    if let stroke {
        path.lineWidth = width
        stroke.setStroke()
        path.stroke()
    }
}

private func renderVariant(number: Int, name: String, dark: Bool, draw: () -> Void, to url: URL) throws {
    let canvas = Canvas(background: dark ? ink : paper)
    drawGrid(
        dark: dark,
        origin: NSPoint(x: 590, y: 78),
        size: NSSize(width: 610, height: 564),
        spacing: 48
    )
    drawBrand(number: number, name: name, dark: dark)
    draw()
    try canvas.finish(to: url)
}

private func sineWave() {
    for harmonic in 0..<3 {
        let amplitude = CGFloat(118 - harmonic * 32)
        let phase = CGFloat(harmonic) * 0.62
        let points = (0...360).map { index -> NSPoint in
            let t = CGFloat(index) / 360
            return NSPoint(
                x: 620 + t * 550,
                y: 350 + sin(t * .pi * 4 + phase) * amplitude
            )
        }
        strokePolyline(
            points,
            color: orange.withAlphaComponent(1.0 - CGFloat(harmonic) * 0.26),
            width: harmonic == 0 ? 5 : 2
        )
    }
}

private func fourierBars() {
    let centerY: CGFloat = 350
    let count = 41
    for index in 0..<count {
        let normalized = CGFloat(index - count / 2) / CGFloat(count / 2)
        let envelope = exp(-2.25 * normalized * normalized)
        let rhythm = 0.35 + 0.65 * abs(sin(CGFloat(index) * 1.73))
        let barHeight = 42 + 260 * envelope * rhythm
        let x = 618 + CGFloat(index) * 14
        let rect = NSRect(x: x, y: centerY - barHeight / 2, width: 6, height: barHeight)
        orange.withAlphaComponent(0.35 + 0.65 * envelope).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
    }
    strokePolyline(
        [NSPoint(x: 610, y: centerY), NSPoint(x: 1200, y: centerY)],
        color: ink.withAlphaComponent(0.35),
        width: 1
    )
}

private func lissajous() {
    let points = (0...1000).map { index -> NSPoint in
        let t = CGFloat(index) / 1000 * .pi * 2
        return NSPoint(
            x: 895 + 246 * sin(3 * t + .pi / 2),
            y: 350 + 246 * sin(4 * t)
        )
    }
    strokePolyline(points, color: orange, width: 3)
    for index in stride(from: 0, through: 1000, by: 100) {
        circle(center: points[index], radius: 5, fill: paper)
    }
}

private func polarRose() {
    let points = (0...1200).map { index -> NSPoint in
        let theta = CGFloat(index) / 1200 * .pi * 2
        let radius = 240 * cos(5 * theta)
        return NSPoint(
            x: 895 + radius * cos(theta),
            y: 350 + radius * sin(theta)
        )
    }
    strokePolyline(points, color: orange, width: 3.5)
    circle(center: NSPoint(x: 895, y: 350), radius: 8, fill: ink)
}

private func phaseSpace() {
    let center = NSPoint(x: 895, y: 350)
    for orbit in 0..<7 {
        let radius = CGFloat(42 + orbit * 31)
        let points = (0...360).map { index -> NSPoint in
            let t = CGFloat(index) / 360 * .pi * 2
            return NSPoint(
                x: center.x + cos(t) * radius * 1.18,
                y: center.y + sin(t) * radius * 0.72 + sin(t * 3) * 9
            )
        }
        strokePolyline(
            points,
            color: orange.withAlphaComponent(0.32 + CGFloat(orbit) * 0.09),
            width: orbit == 6 ? 3 : 1.5
        )
    }
    circle(center: center, radius: 7, fill: orange)
}

private func sampledSignal() {
    let points = (0...28).map { index -> NSPoint in
        let t = CGFloat(index) / 28
        let y = 350 + sin(t * .pi * 5) * 145 * (0.4 + 0.6 * cos((t - 0.5) * .pi))
        return NSPoint(x: 620 + t * 550, y: y)
    }
    strokePolyline(points, color: ink.withAlphaComponent(0.48), width: 1.5, dash: [5, 6])
    for point in points {
        strokePolyline(
            [NSPoint(x: point.x, y: 350), point],
            color: orange.withAlphaComponent(0.45),
            width: 2
        )
        circle(center: point, radius: 5, fill: orange)
    }
}

private func spectrogram() {
    let columns = 20
    let rows = 14
    let cell: CGFloat = 24
    let gap: CGFloat = 5
    for column in 0..<columns {
        for row in 0..<rows {
            let wave = sin(CGFloat(column) * 0.55 + CGFloat(row) * 0.92)
            let diagonal = cos(CGFloat(column - row) * 0.38)
            let value = max(0, (wave + diagonal + 1.4) / 3.4)
            let x = 622 + CGFloat(column) * (cell + gap)
            let y = 145 + CGFloat(row) * (cell + gap)
            orange.withAlphaComponent(0.08 + value * 0.92).setFill()
            NSBezierPath(
                roundedRect: NSRect(x: x, y: y, width: cell, height: cell),
                xRadius: 4,
                yRadius: 4
            ).fill()
        }
    }
}

private func primePulse() {
    let primes: Set<Int> = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]
    for value in 1...40 {
        let x = 610 + CGFloat(value - 1) * 14.5
        let isPrime = primes.contains(value)
        let h: CGFloat = isPrime ? 230 : 42
        let color = isPrime ? orange : ink.withAlphaComponent(0.14)
        color.setFill()
        NSBezierPath(
            roundedRect: NSRect(x: x, y: 350 - h / 2, width: 6, height: h),
            xRadius: 3,
            yRadius: 3
        ).fill()
    }
}

private func binaryRhythm() {
    let sequence = Array("1011010010110101100101011010011010110010")
    for (index, bit) in sequence.enumerated() {
        let column = index % 14
        let row = index / 14
        let center = NSPoint(x: 640 + CGFloat(column) * 39, y: 430 - CGFloat(row) * 82)
        if bit == "1" {
            circle(center: center, radius: 13, fill: orange)
        } else {
            circle(center: center, radius: 13, stroke: paper.withAlphaComponent(0.34), width: 2)
        }
    }
}

private func goldenSpiral() {
    let points = (0...900).map { index -> NSPoint in
        let theta = CGFloat(index) / 900 * .pi * 7.2
        let radius = 7 * exp(0.15 * theta)
        return NSPoint(
            x: 900 + radius * cos(theta),
            y: 350 + radius * sin(theta)
        )
    }
    strokePolyline(points, color: orange, width: 4)

    let goldenRect = NSRect(x: 650, y: 110, width: 500, height: 480)
    ink.withAlphaComponent(0.18).setStroke()
    let outline = NSBezierPath(rect: goldenRect)
    outline.lineWidth = 1.5
    outline.stroke()
}

private let outputDirectory: URL = {
    if CommandLine.arguments.count > 1 {
        return URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    }
    return URL(fileURLWithPath: "build/gumroad-assets/math-variants", isDirectory: true)
}()

try FileManager.default.createDirectory(
    at: outputDirectory,
    withIntermediateDirectories: true
)

let variants: [(String, Bool, () -> Void)] = [
    ("sine-waves", true, sineWave),
    ("fourier-bars", false, fourierBars),
    ("lissajous", true, lissajous),
    ("polar-rose", false, polarRose),
    ("phase-space", true, phaseSpace),
    ("sampled-signal", false, sampledSignal),
    ("spectrogram", true, spectrogram),
    ("prime-pulse", false, primePulse),
    ("binary-rhythm", true, binaryRhythm),
    ("golden-spiral", false, goldenSpiral),
]

var outputURLs: [URL] = []
for (index, variant) in variants.enumerated() {
    let url = outputDirectory.appendingPathComponent(
        String(format: "%02d-%@.png", index + 1, variant.0)
    )
    try renderVariant(
        number: index + 1,
        name: variant.0.replacingOccurrences(of: "-", with: " "),
        dark: variant.1,
        draw: variant.2,
        to: url
    )
    outputURLs.append(url)
}

let contactWidth = 1280
let contactHeight = 1800
let contactBitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: contactWidth,
    pixelsHigh: contactHeight,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
contactBitmap.size = NSSize(width: contactWidth, height: contactHeight)
let contactContext = NSGraphicsContext(bitmapImageRep: contactBitmap)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = contactContext
ink.setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: contactWidth, height: contactHeight)).fill()

for (index, url) in outputURLs.enumerated() {
    guard let image = NSImage(contentsOf: url) else { continue }
    let column = index % 2
    let row = index / 2
    image.draw(
        in: NSRect(
            x: CGFloat(column * 640),
            y: CGFloat(contactHeight - (row + 1) * 360),
            width: 640,
            height: 360
        ),
        from: NSRect(x: 0, y: 0, width: width, height: height),
        operation: .copy,
        fraction: 1
    )
}
contactContext.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

let contactURL = outputDirectory.appendingPathComponent("contact-sheet.png")
guard let contactData = contactBitmap.representation(using: .png, properties: [:]) else {
    throw CocoaError(.fileWriteUnknown)
}
try contactData.write(to: contactURL)

let thumbnailSize = 1200
let thumbnailBitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: thumbnailSize,
    pixelsHigh: thumbnailSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
thumbnailBitmap.size = NSSize(width: thumbnailSize, height: thumbnailSize)
let thumbnailContext = NSGraphicsContext(bitmapImageRep: thumbnailBitmap)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = thumbnailContext
ink.setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: thumbnailSize, height: thumbnailSize)).fill()

drawGrid(
    dark: true,
    origin: NSPoint(x: 110, y: 350),
    size: NSSize(width: 980, height: 700),
    spacing: 70
)

let thumbnailCurve = (0...1200).map { index -> NSPoint in
    let t = CGFloat(index) / 1200 * .pi * 2
    return NSPoint(
        x: 600 + 410 * sin(3 * t + .pi / 2),
        y: 700 + 285 * sin(4 * t)
    )
}
strokePolyline(thumbnailCurve, color: orange, width: 5)
for index in stride(from: 0, through: 1200, by: 120) {
    circle(center: thumbnailCurve[index], radius: 8, fill: paper)
}

NSAttributedString(
    string: "03 / LISSAJOUS",
    attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .medium),
        .foregroundColor: paper.withAlphaComponent(0.58),
        .kern: 2.0,
    ]
).draw(at: NSPoint(x: 112, y: 1090))

NSAttributedString(
    string: "Cadence",
    attributes: [
        .font: NSFont.systemFont(ofSize: 108, weight: .semibold),
        .foregroundColor: paper,
        .kern: -3.4,
    ]
).draw(at: NSPoint(x: 102, y: 150))

NSAttributedString(
    string: "Speak. Release. Done.",
    attributes: [
        .font: NSFont.systemFont(ofSize: 32, weight: .medium),
        .foregroundColor: orange,
        .kern: 0.4,
    ]
).draw(at: NSPoint(x: 110, y: 102))

thumbnailContext.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

let thumbnailURL = outputDirectory.appendingPathComponent("03-lissajous-thumbnail.png")
guard let thumbnailData = thumbnailBitmap.representation(using: .png, properties: [:]) else {
    throw CocoaError(.fileWriteUnknown)
}
try thumbnailData.write(to: thumbnailURL)

print("Generated \(outputURLs.count) variants in \(outputDirectory.path)")
print("Contact sheet: \(contactURL.path)")
print("Lissajous thumbnail: \(thumbnailURL.path)")
