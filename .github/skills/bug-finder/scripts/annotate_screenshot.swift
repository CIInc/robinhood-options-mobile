#!/usr/bin/env swift
// Annotates a screenshot with a highlighted bounding box and pill label,
// or combines two screenshots into a single side-by-side comparison PNG.
//
// Single-image usage:
//   swift -module-cache-path /tmp/swift-module-cache \
//     .github/skills/bug-finder/scripts/annotate_screenshot.swift \
//     --input <src.png> --output <dst.png> \
//     --rect <x1,y1,x2,y2> \
//     --color <red|green|amber> \
//     --label "<short caption>"
//
// Side-by-side comparison usage:
//   swift -module-cache-path /tmp/swift-module-cache \
//     .github/skills/bug-finder/scripts/annotate_screenshot.swift \
//     --side-by-side --before <before.png> --after <after.png> \
//     --output <comparison.png> \
//     [--crop <x1,y1,x2,y2>]
//
// --rect and --crop use normalized top-down fractions in [0.0, 1.0].

import AppKit
import Foundation

func fail(_ message: String) -> Never {
    fputs("error: \(message)\n", stderr)
    exit(1)
}

func parseRect(_ rectStr: String) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
    let parts = rectStr.split(separator: ",").compactMap {
        Double($0.trimmingCharacters(in: .whitespaces))
    }
    guard parts.count == 4 else {
        fail("rect must be 4 comma-separated fractions: x1,y1,x2,y2")
    }
    return (CGFloat(parts[0]), CGFloat(parts[1]), CGFloat(parts[2]), CGFloat(parts[3]))
}

func loadCGImage(_ path: String) -> CGImage {
    guard let srcImage = NSImage(contentsOfFile: path),
          let cgImage = srcImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fail("failed to load image at \(path)")
    }
    return cgImage
}

func makeBitmap(width: Int, height: Int) -> NSBitmapImageRep {
    guard let rep = NSBitmapImageRep(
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
    ) else {
        fail("failed to allocate output bitmap")
    }
    return rep
}

func savePNG(_ rep: NSBitmapImageRep, to path: String) {
    let dstURL = URL(fileURLWithPath: path)
    do {
        try FileManager.default.createDirectory(
            at: dstURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            fail("failed to encode PNG")
        }
        try pngData.write(to: dstURL)
    } catch {
        fail("failed to save \(path): \(error)")
    }
    print("Saved \(path) (\(rep.pixelsWide)x\(rep.pixelsHigh))")
}

func cropCGImage(_ image: CGImage, frac: (CGFloat, CGFloat, CGFloat, CGFloat)) -> CGImage {
    let w = CGFloat(image.width)
    let h = CGFloat(image.height)
    let rect = CGRect(
        x: max(0, frac.0 * w),
        y: max(0, frac.1 * h),
        width: min(w, (frac.2 - frac.0) * w),
        height: min(h, (frac.3 - frac.1) * h)
    ).integral
    guard let cropped = image.cropping(to: rect) else {
        fail("failed to crop image with rect \(rect)")
    }
    return cropped
}

var sideBySide = false
var inputPath: String?
var beforePath: String?
var afterPath: String?
var outputPath: String?
var rectArg: String?
var cropArg: String?
var colorArg = "red"
var labelText = ""

let args = Array(CommandLine.arguments.dropFirst())
var i = 0
while i < args.count {
    switch args[i] {
    case "--side-by-side":
        sideBySide = true
    case "--input":
        i += 1
        guard i < args.count else { fail("missing value for --input") }
        inputPath = args[i]
    case "--before":
        i += 1
        guard i < args.count else { fail("missing value for --before") }
        beforePath = args[i]
    case "--after":
        i += 1
        guard i < args.count else { fail("missing value for --after") }
        afterPath = args[i]
    case "--output":
        i += 1
        guard i < args.count else { fail("missing value for --output") }
        outputPath = args[i]
    case "--rect":
        i += 1
        guard i < args.count else { fail("missing value for --rect") }
        rectArg = args[i]
    case "--crop":
        i += 1
        guard i < args.count else { fail("missing value for --crop") }
        cropArg = args[i]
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

guard let dstPath = outputPath else {
    fail("required argument: --output <dst.png>")
}

if sideBySide {
    guard let bPath = beforePath, let aPath = afterPath else {
        fail("--side-by-side requires --before <png> and --after <png>")
    }
    var beforeCG = loadCGImage(bPath)
    var afterCG = loadCGImage(aPath)
    if let cropStr = cropArg {
        let frac = parseRect(cropStr)
        beforeCG = cropCGImage(beforeCG, frac: frac)
        afterCG = cropCGImage(afterCG, frac: frac)
    }

    let gap = 24
    let pad = 24
    let headerH = 56
    let panelH = max(beforeCG.height, afterCG.height)
    let outW = pad * 3 + beforeCG.width + afterCG.width
    let outH = pad * 2 + headerH + panelH

    let rep = makeBitmap(width: outW, height: outH)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let cg = NSGraphicsContext.current!.cgContext

    NSColor(calibratedWhite: 0.96, alpha: 1.0).setFill()
    NSRect(x: 0, y: 0, width: outW, height: outH).fill()

    let titleFont = NSFont.boldSystemFont(ofSize: 30)
    let beforeAttrs: [NSAttributedString.Key: Any] = [
        .font: titleFont,
        .foregroundColor: NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.15, alpha: 1.0),
    ]
    let afterAttrs: [NSAttributedString.Key: Any] = [
        .font: titleFont,
        .foregroundColor: NSColor(calibratedRed: 0.09, green: 0.64, blue: 0.29, alpha: 1.0),
    ]

    let labelY = CGFloat(outH - pad - headerH + 12)
    ("BEFORE" as NSString).draw(at: NSPoint(x: CGFloat(pad), y: labelY), withAttributes: beforeAttrs)
    ("AFTER" as NSString).draw(
        at: NSPoint(x: CGFloat(pad * 2 + beforeCG.width), y: labelY),
        withAttributes: afterAttrs
    )

    cg.draw(
        beforeCG,
        in: CGRect(x: pad, y: pad, width: beforeCG.width, height: beforeCG.height)
    )
    cg.draw(
        afterCG,
        in: CGRect(
            x: pad * 2 + beforeCG.width,
            y: pad,
            width: afterCG.width,
            height: afterCG.height
        )
    )

    NSGraphicsContext.restoreGraphicsState()
    savePNG(rep, to: dstPath)
    exit(0)
}

guard let srcPath = inputPath, let rectStr = rectArg else {
    fail("single-image mode requires: --input, --output, --rect x1,y1,x2,y2")
}

let (x1f, y1f, x2f, y2f) = parseRect(rectStr)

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

let cgImage = loadCGImage(srcPath)
let w = cgImage.width
let h = cgImage.height

let rep = makeBitmap(width: w, height: h)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSGraphicsContext.current!.cgContext.draw(cgImage, in: NSRect(x: 0, y: 0, width: w, height: h))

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
    let pillPath = NSBezierPath(
        roundedRect: pillRect,
        xRadius: pillH * 0.32,
        yRadius: pillH * 0.32
    )
    color.withAlphaComponent(0.95).setFill()
    pillPath.fill()

    (labelText as NSString).draw(
        at: NSPoint(x: pillRect.minX + padX, y: pillRect.minY + padY),
        withAttributes: attrs
    )
}

NSGraphicsContext.restoreGraphicsState()
savePNG(rep, to: dstPath)
