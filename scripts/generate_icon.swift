import AppKit
import Foundation

let scriptURL = URL(fileURLWithPath: #filePath)
let projectRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()

let scales: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIconSet(svgURL: URL, iconsetDir: URL, logoURL: URL) {
    guard let svgImage = NSImage(contentsOf: svgURL) else {
        fatalError("Failed to load \(svgURL.path)")
    }

    try? FileManager.default.removeItem(at: iconsetDir)
    try! FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

    for item in scales {
        let destURL = iconsetDir.appendingPathComponent(item.name)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: item.px,
            pixelsHigh: item.px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fatalError("Failed to allocate bitmap for \(item.name)")
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        svgImage.draw(
            in: NSRect(x: 0, y: 0, width: item.px, height: item.px),
            from: NSRect(origin: .zero, size: svgImage.size),
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            fatalError("Failed to generate PNG for \(item.name)")
        }
        try! pngData.write(to: destURL)
    }

    // Save 512x512 preview
    if let logoRep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: 512,
        pixelsHigh: 512,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: logoRep)
        NSGraphicsContext.current?.imageInterpolation = .high
        svgImage.draw(
            in: NSRect(x: 0, y: 0, width: 512, height: 512),
            from: NSRect(origin: .zero, size: svgImage.size),
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        if let pngData = logoRep.representation(using: .png, properties: [:]) {
            try? pngData.write(to: logoURL)
        }
    }
}

// 1. Render Primary / Dark Iconset
let darkSvgURL = projectRoot.appendingPathComponent("img/icon_dark.svg")
let primaryIconset = projectRoot.appendingPathComponent("Resources/AppIcon.iconset")
let darkLogo = projectRoot.appendingPathComponent("img/logo.png")
let darkResPNG = projectRoot.appendingPathComponent("Resources/AppIcon-Dark.png")
renderIconSet(svgURL: darkSvgURL, iconsetDir: primaryIconset, logoURL: darkLogo)
try? FileManager.default.removeItem(at: darkResPNG)
try! FileManager.default.copyItem(at: darkLogo, to: darkResPNG)

// 2. Render Light Iconset
let lightSvgURL = projectRoot.appendingPathComponent("img/icon_light.svg")
let lightIconset = projectRoot.appendingPathComponent("Resources/AppIcon-Light.iconset")
let lightLogo = projectRoot.appendingPathComponent("img/logo-light.png")
let lightResPNG = projectRoot.appendingPathComponent("Resources/AppIcon-Light.png")
renderIconSet(svgURL: lightSvgURL, iconsetDir: lightIconset, logoURL: lightLogo)
try? FileManager.default.removeItem(at: lightResPNG)
try! FileManager.default.copyItem(at: lightLogo, to: lightResPNG)

print("Icons generated successfully (Dark & Light)!")
