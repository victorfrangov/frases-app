// swift tools/make_icon.swift
// Draws the app icon: a black ñ with a stroke of highlighter behind it, on white paper.
import AppKit
import ImageIO

let size = 1024.0
let context = CGContext(
    data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

NSColor.white.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()
NSColor(srgbRed: 1, green: 0xE1 / 255, blue: 0x3A / 255, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 112, y: 208, width: size - 224, height: 380), xRadius: 40, yRadius: 40).fill()

let serif = NSFont.systemFont(ofSize: 820, weight: .semibold).fontDescriptor.withDesign(.serif)!
let font = NSFont(descriptor: serif, size: 820)!
let letter = NSAttributedString(string: "ñ", attributes: [.font: font, .foregroundColor: NSColor.black])
// `ink` is measured from the baseline, but text is drawn from the bottom of its line.
let ink = letter.boundingRect(with: .zero, options: [.usesDeviceMetrics])
letter.draw(at: NSPoint(x: size / 2 - ink.midX, y: size / 2 - ink.midY + font.descender))

let file = URL(filePath: #filePath).appending(path: "../../App/Assets.xcassets/AppIcon.appiconset/icon.png").standardized
let png = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(png, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(png), "couldn't write \(file.path)")
