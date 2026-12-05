// Draws the shared test pictures in ocr/fixtures/ from ocr/fixtures/recipe.txt.
// Run once, from the package root, on a Mac:  swift ocr/make-fixtures.swift
// The output is checked in and pinned by ocr/ocr-files.sha256; the builds'
// tests read the pictures, never this script. Re-running it is a deliberate
// change to every build's fixtures (fonts differ between macOS releases).
//
//   light.png  black on white, 1170 px wide, like a phone screenshot
//   dark.png   the same, white on near-black, like a dark-mode screenshot
//   page.png   a cookbook page: serif, off-white, turned 2 degrees, with noise
//   exif-6.jpg light.png stored turned a quarter left, EXIF orientation 6
//   tall.png   1170 x 6000, the recipe three times, a long scrolling capture
//   tall.txt   what tall.png says
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "ocr/fixtures")
let recipe = try! String(contentsOf: dir.appendingPathComponent("recipe.txt"), encoding: .utf8)
let lines = recipe.split(separator: "\n", omittingEmptySubsequences: false).map(String.init).filter { !$0.isEmpty }
let sectionStarts: Set<String> = ["Ingredients", "Steps"]

/// An 8-bit gray bitmap filled with `background`, text drawn in `ink`.
func render(width: Int, height: Int, lines: [String], font: String, size: CGFloat, pitch: CGFloat,
            sectionGap: CGFloat, background: CGFloat, ink: CGFloat, top: CGFloat = 80) -> CGContext {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.setFillColor(gray: background, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let ctFont = CTFontCreateWithName(font as CFString, size, nil)
    let color = CGColor(gray: ink, alpha: 1)
    var y = CGFloat(height) - top
    for (i, line) in lines.enumerated() {
        if i > 0 && sectionStarts.contains(line) { y -= sectionGap }
        let attributed = NSAttributedString(string: line, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ])
        let ctLine = CTLineCreateWithAttributedString(attributed)
        ctx.textPosition = CGPoint(x: 60, y: y - size)
        CTLineDraw(ctLine, ctx)
        y -= pitch
    }
    return ctx
}

func write(_ image: CGImage, _ name: String, type: UTType, properties: [CFString: Any] = [:]) {
    let url = dir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, properties as CFDictionary)
    precondition(CGImageDestinationFinalize(dest), "could not write \(name)")
    print("wrote \(name) \(image.width)x\(image.height)")
}

// light and dark: a phone screenshot's proportions.
let light = render(width: 1170, height: 1700, lines: lines, font: "Helvetica", size: 40, pitch: 64,
                   sectionGap: 56, background: 1, ink: 0.05)
write(light.makeImage()!, "light.png", type: .png)
let dark = render(width: 1170, height: 1700, lines: lines, font: "Helvetica", size: 40, pitch: 64,
                  sectionGap: 56, background: 0.07, ink: 0.93)
write(dark.makeImage()!, "dark.png", type: .png)

// page: a serif page, turned 2 degrees, then speckle from a fixed seed.
let flat = render(width: 1600, height: 1600, lines: lines, font: "Times New Roman", size: 44, pitch: 70,
                  sectionGap: 60, background: 0.94, ink: 0.12, top: 140)
let page = CGContext(data: nil, width: 1600, height: 1600, bitsPerComponent: 8, bytesPerRow: 1600,
                     space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
page.setFillColor(gray: 0.94, alpha: 1)
page.fill(CGRect(x: 0, y: 0, width: 1600, height: 1600))
page.translateBy(x: 800, y: 800)
page.rotate(by: 2 * .pi / 180)
page.translateBy(x: -800, y: -800)
page.draw(flat.makeImage()!, in: CGRect(x: 0, y: 0, width: 1600, height: 1600))
var seed: UInt32 = 20_261_130
let pixels = page.data!.assumingMemoryBound(to: UInt8.self)
for i in 0..<(1600 * 1600) {
    seed = seed &* 1_664_525 &+ 1_013_904_223
    // Speckle on about one pixel in 25: a scanner's dust, not a film of grain.
    guard (seed >> 16) % 25 == 0 else { continue }
    let noise = Int(seed >> 24) % 121 - 60
    pixels[i] = UInt8(max(0, min(255, Int(pixels[i]) + noise)))
}
write(page.makeImage()!, "page.png", type: .png)

// exif-6: light.png turned a quarter left, so a reader that honours EXIF 6
// (turn a quarter right to show) sees it upright.
let lightImage = light.makeImage()!
let turned = CGContext(data: nil, width: lightImage.height, height: lightImage.width, bitsPerComponent: 8,
                       bytesPerRow: lightImage.height, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGImageAlphaInfo.none.rawValue)!
turned.translateBy(x: CGFloat(lightImage.height), y: 0)
turned.rotate(by: .pi / 2)
turned.draw(lightImage, in: CGRect(x: 0, y: 0, width: lightImage.width, height: lightImage.height))
write(turned.makeImage()!, "exif-6.jpg", type: .jpeg, properties: [
    kCGImagePropertyOrientation: 6,
    kCGImageDestinationLossyCompressionQuality: 0.9,
])

// tall: the recipe three times down a 6000 px capture.
let tallLines = lines + lines + lines
let tall = render(width: 1170, height: 6000, lines: tallLines, font: "Helvetica", size: 40, pitch: 110,
                  sectionGap: 40, background: 1, ink: 0.05)
write(tall.makeImage()!, "tall.png", type: .png)
try! (tallLines.joined(separator: "\n") + "\n").write(to: dir.appendingPathComponent("tall.txt"),
                                                      atomically: true, encoding: .utf8)
