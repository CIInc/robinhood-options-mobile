#!/usr/bin/env swift
// Annotates a screenshot with a highlighted bounding box and pill label.
//
// Usage:
//   swift -module-cache-path /tmp/swift-module-cache \
//     .github/skills/bug-finder/scripts/annotate_screenshot.swift \
//     --input <src.png> --output <dst.png> \
//     --rect <x1,y1,x2,y2> \
//     --color <red|green|amber> \
//     --label "<short caption>"
//
// --rect uses normalized top-down fractions in [0.0, 1.0].

import AppKit
import Foundation

func fail(_ message: String) -> Never {
    fputs("error: \(message)\n", stderr)
    exit(1)
}

var inputPath: String?
var outputPath: String?
var rectArg: String?
var colorArg = "red"
var labelText = ""

let args = Array(CommandLine.arguments.dropFirst())
var i = 0
while i < args.count {
    switch args[i] {
    case "--input":
        i += 1
        guard i < args.count else { fail("missing value for --input") }
        inputPath = args[i]
    case "--output":
        i += 1
        guard i < args.count else { fail("missing value for --output") }
        outputPath = args[i]
    case "--rect":
        i += 1
        guard i < args.count else { fail("missing value for --rect") }
        rectArg = args[i]
    case "--color":
        i += 1
        guard i < args.count else { fail("missing value for --color") }
        colorArg = args[i].lowercased()
    case "--label":
        i += 1
        guard i < args.count else { fail("missing value for --label") }
        labelText = args[i]
    default:
        fail("unknown argument: \(args[i])")
    }
    i += 1
}

guard let srcPath = inputPath, let dstPath = outputPath, let rectStr = rectArg else {
    fail("required arguments: --input, --output, --rect x1,y1,x2,y2")
}

let parts = rectStr.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
guard parts.count == 4 else {
    fail("--rect must be 4 comma-separated fractions: x1,y1,x2,y2")
}

let x1f = CGFloat(parts[0])
let y1f = CGFloat(parts[1])
let x2f = CGFloat(parts[2])
let y2f = CGFloat(parts[3])

let color: NSColor
switch colorArg {
case "green":
    color = NSColor(calibratedRed: 0.09, green: 0.64, blue: 0.29, alpha: 1.0)
case "amber", "orange":
    color = NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
case "red":
    color = NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.15, alpha: 1.0)
default:
    fail("unsupported --color: \(colorArg) (use red, green, or amber)")
}

guard let srcImage = NSImage(contentsOfFile: srcPath),
      let cgImage = srcImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fail("failed to load image at \(srcPath)")
}

let w = cgImage.width
let h = cgImage.height

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: w,
    pixelsHigh: h,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fail("failed to allocate output bitmap")
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let fullRect = NSRect(x: 0, y: 0, width: w, height: h)
NSGraphicsContext.current!.cgContext.draw(cgImage, in: fullRect)

let x1 = x1f * CGFloat(w)
let x2 = x2f * CGFloat(w)
let yTop = y1f * CGFloat(h)
let yBot = y2f * CGFloat(h)
let boxRect = NSRect(x: x1, y: CGFloat(h) - yBot, width: x2 - x1, height: yBot - yTop)

let boxPath = NSBezierPath(roundedRect: boxRect, xRadius: 20, yRadius: 20)
color.withAlphaComponent(0.09).setFill()
boxPath.fill()
color.withAlphaComponent(0.95).setStroke()
boxPath.lineWidth = max(4, CGFloat(w) * 0.0065)
boxPath.stroke()

if !labelText.isEmpty {
    let fontSize = max(20, CGFloat(w) * 0.025)
    let font = NSFont.boldSystemFont(ofSize: fontSize)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
    ]
    let textSize = (labelText as NSString).size(withAttributes: attrs)
    let padX = fontSize * 0.72
    let padY = fontSize * 0.34
    let pillW = textSize.width + padX * 2
    let pillH = textSize.height + padY * 2

    // Place pill below the box by default, or above if near bottom edge.
    var pillY = boxRect.minY - pillH - 12
    if pillY < 16 {
        pillY = min(CGFloat(h) - pillH - 16, boxRect.maxY + 12)
    }
    let pillX = max(16, min(x1, CGFloat(w) - pillW - 16))
    let pillRect = NSRect(x: pillX, y: pillY, width: pillW, height: pillH)
    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH * 0.32, yRadius: pillH * 0.32)
    color.withAlphaComponent(0.95).setFill()
    pillPath.fill()

    (labelText as NSString).draw(
        at: NSPoint(x: pillRect.minX + padX, y: pillRect.minY + padY),
        withAttributes: attrs
    )
}

NSGraphicsContext.restoreGraphicsState()

let dstURL = URL(fileURLWithPath: dstPath)
try FileManager.default.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fail("failed to encode PNG")
}
try pngData.write(to: dstURL)
print("Saved \(dstPath) (\(w)x\(h))")
