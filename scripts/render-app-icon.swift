#!/usr/bin/env swift
import AppKit

struct IconSet: Decodable {
    struct Entry: Decodable {
        let filename: String
        let size: String
        let scale: String

        var pixels: Int {
            guard let points = Int(size.split(separator: "x")[0]),
                  let factor = Int(scale.dropLast()) else { return 0 }
            return points * factor
        }
    }

    let images: [Entry]
}

let assets = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Resources/Assets.xcassets", isDirectory: true)
let iconset = assets.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
let entries = try JSONDecoder().decode(
    IconSet.self, from: Data(contentsOf: iconset.appendingPathComponent("Contents.json"))
).images
guard let source = NSImage(contentsOf: assets.appendingPathComponent("QLMark.imageset/QLMark.png")) else {
    fatalError("Missing the First Light source artwork in QLMark.imageset.")
}

for entry in entries {
    let pixels = entry.pixels
    let side = CGFloat(pixels)
    let canvas = NSRect(x: 0, y: 0, width: side, height: side)
    // Match the optical inset of a macOS Dock icon.
    let tile = canvas.insetBy(dx: (side * 0.10).rounded(), dy: (side * 0.10).rounded())
    guard pixels > 0, let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        fatalError("Could not allocate \(entry.filename).")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    context.cgContext.clear(canvas)
    source.draw(in: tile, from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not encode \(entry.filename).")
    }
    try png.write(to: iconset.appendingPathComponent(entry.filename))
}
