#!/usr/bin/env swift
// Renders the iDrive app icon with CoreGraphics. No external assets or tools
// beyond the macOS SDK are required, so the icon can be regenerated anywhere.
//
// Usage: swift scripts/make-icon.swift <output.png> [size]

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let outputPath = arguments.count > 1 ? arguments[1] : "Resources/icon-1024.png"
let pixelSize = arguments.count > 2 ? (Int(arguments[2]) ?? 1024) : 1024

let S = CGFloat(pixelSize)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
    data: nil,
    width: pixelSize,
    height: pixelSize,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Could not create bitmap context")
}

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
}

// macOS-style icon grid: 824pt artwork centred on a 1024pt canvas.
let inset = S * 100 / 1024
let box = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
let radius = box.width * 185 / 824

func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height)
}

func length(_ v: CGFloat) -> CGFloat { v * box.width }

// MARK: Background squircle

let squircle = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)

// Soft drop shadow under the icon tile.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -S * 0.012), blur: S * 0.028, color: rgb(0x1B1240, 0.35))
ctx.addPath(squircle)
ctx.setFillColor(rgb(0x5A4FFF))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(squircle)
ctx.clip()

// Indigo -> violet diagonal gradient.
let background = gradient([rgb(0x4F46FF), rgb(0x7C4DFF), rgb(0xB44CFF)], [0, 0.52, 1])
ctx.drawLinearGradient(
    background,
    start: CGPoint(x: box.minX, y: box.maxY),
    end: CGPoint(x: box.maxX, y: box.minY),
    options: []
)

// Aurora glow in the top-left corner.
let glow = gradient([rgb(0xFFFFFF, 0.28), rgb(0xFFFFFF, 0.0)], [0, 1])
ctx.drawRadialGradient(
    glow,
    startCenter: CGPoint(x: box.minX + box.width * 0.22, y: box.maxY - box.height * 0.18),
    startRadius: 0,
    endCenter: CGPoint(x: box.minX + box.width * 0.22, y: box.maxY - box.height * 0.18),
    endRadius: box.width * 0.72,
    options: []
)

// Vignette at the bottom for depth.
let vignette = gradient([rgb(0x1A0F52, 0.0), rgb(0x1A0F52, 0.30)], [0, 1])
ctx.drawLinearGradient(
    vignette,
    start: CGPoint(x: box.midX, y: box.minY + box.height * 0.35),
    end: CGPoint(x: box.midX, y: box.minY),
    options: []
)

// Thin inner highlight along the top edge.
ctx.saveGState()
let inner = CGPath(roundedRect: box.insetBy(dx: S * 0.004, dy: S * 0.004), cornerWidth: radius * 0.98, cornerHeight: radius * 0.98, transform: nil)
ctx.addPath(inner)
ctx.setStrokeColor(rgb(0xFFFFFF, 0.22))
ctx.setLineWidth(S * 0.006)
ctx.strokePath()
ctx.restoreGState()

// MARK: Drive tray

let bodyRect = CGRect(x: point(0.255, 0.205).x, y: point(0.255, 0.205).y, width: length(0.49), height: length(0.155))
let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: length(0.05), cornerHeight: length(0.05), transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -length(0.02)), blur: length(0.05), color: rgb(0x160C4A, 0.40))
ctx.addPath(bodyPath)
ctx.clip()
let bodyGradient = gradient([rgb(0xFFFFFF, 0.98), rgb(0xE4E1FF, 0.92)], [0, 1])
ctx.drawLinearGradient(
    bodyGradient,
    start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
    end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
    options: []
)
// Glass highlight on the upper half of the tray.
ctx.addPath(CGPath(roundedRect: CGRect(x: bodyRect.minX, y: bodyRect.midY, width: bodyRect.width, height: bodyRect.height * 0.5), cornerWidth: length(0.02), cornerHeight: length(0.02), transform: nil))
ctx.setFillColor(rgb(0xFFFFFF, 0.35))
ctx.fillPath()
ctx.restoreGState()

// Slot and status light.
let slotRect = CGRect(x: point(0.31, 0.27).x, y: point(0.31, 0.27).y, width: length(0.28), height: length(0.026))
let slot = CGPath(roundedRect: slotRect, cornerWidth: slotRect.height / 2, cornerHeight: slotRect.height / 2, transform: nil)
ctx.addPath(slot)
ctx.setFillColor(rgb(0x4B3FE0, 0.85))
ctx.fillPath()

let led = point(0.675, 0.283)
let ledRadius = length(0.017)
ctx.setFillColor(rgb(0x22C55E))
ctx.fillEllipse(in: CGRect(x: led.x - ledRadius, y: led.y - ledRadius, width: ledRadius * 2, height: ledRadius * 2))

// MARK: Cloud

let cloudRects = [
    CGRect(x: point(0.30, 0.40).x, y: point(0.30, 0.40).y, width: length(0.40), height: length(0.15)),
]
let circles: [(CGFloat, CGFloat, CGFloat)] = [
    (0.50, 0.475, 0.150),
    (0.365, 0.525, 0.112),
    (0.630, 0.515, 0.122),
]

func cloudPath() -> CGPath {
    let path = CGMutablePath()
    for rect in cloudRects {
        path.addRoundedRect(in: rect, cornerWidth: length(0.07), cornerHeight: length(0.07))
    }
    for (cx, cy, r) in circles {
        let center = point(cx, cy)
        path.addEllipse(in: CGRect(x: center.x - length(r), y: center.y - length(r), width: length(r) * 2, height: length(r) * 2))
    }
    return path
}

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -length(0.025)), blur: length(0.06), color: rgb(0x1A0F52, 0.38))
ctx.addPath(cloudPath())
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillPath()
ctx.restoreGState()

// Soft shading inside the cloud for volume.
ctx.saveGState()
ctx.addPath(cloudPath())
ctx.clip()
let cloudShade = gradient([rgb(0xFFFFFF, 0.0), rgb(0xCFC8FF, 0.55)], [0.35, 1])
ctx.drawLinearGradient(
    cloudShade,
    start: CGPoint(x: box.midX, y: point(0, 0.66).y),
    end: CGPoint(x: box.midX, y: point(0, 0.34).y),
    options: []
)
ctx.restoreGState()

// Sync arrow rising from the drive into the cloud.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -length(0.008)), blur: length(0.02), color: rgb(0x1A0F52, 0.35))
let arrow = CGMutablePath()
let tip = point(0.735, 0.575)
arrow.move(to: tip)
arrow.addLine(to: point(0.685, 0.505))
arrow.addLine(to: point(0.717, 0.505))
arrow.addLine(to: point(0.717, 0.415))
arrow.addLine(to: point(0.753, 0.415))
arrow.addLine(to: point(0.753, 0.505))
arrow.addLine(to: point(0.785, 0.505))
arrow.closeSubpath()
ctx.addPath(arrow)
ctx.setFillColor(rgb(0x34D399))
ctx.fillPath()
ctx.restoreGState()

// Inner shadow line at the very bottom of the tile.
ctx.restoreGState() // end squircle clip

// MARK: Write PNG

guard let image = ctx.makeImage() else { fatalError("Could not render image") }
let url = URL(fileURLWithPath: outputPath)
try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Could not create destination")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(outputPath)") }
print("Wrote \(outputPath) (\(pixelSize)x\(pixelSize))")
