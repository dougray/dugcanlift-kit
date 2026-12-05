import CoreGraphics
import Foundation
import ImageIO
import LiftCore
import XCTest
@testable import LiftPhotoText

/// Vision against the shared pictures in ocr/fixtures/. Not the spec's quality
/// bar (that is for Tesseract on Android and the web); a guard that the
/// wiring -- orientation, order, blocks, the join -- is right.
final class VisionRecipeReaderTests: XCTestCase {

    private static func fixture(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // LiftPhotoTextTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // the package root
            .appendingPathComponent("ocr/fixtures/\(name)")
    }

    private func picture(_ name: String) throws -> (image: CGImage, orientation: CGImagePropertyOrientation) {
        try XCTUnwrap(VisionRecipeReader.image(from: Data(contentsOf: Self.fixture(name))))
    }

    private func reference() throws -> String {
        try String(contentsOf: Self.fixture("recipe.txt"), encoding: .utf8)
    }

    private func accuracy(_ name: String) async throws -> Double {
        let p = try picture(name)
        let text = try await VisionRecipeReader.text(from: [(p.image, p.orientation)])
        return PhotoRecipeText.wordAccuracy(reference: try reference(), read: text)
    }

    func testLightPictureReadsWell() async throws {
        let score = try await accuracy("light.png")
        XCTAssertGreaterThanOrEqual(score, 0.9)
    }

    func testDarkPictureReadsWell() async throws {
        let score = try await accuracy("dark.png")
        XCTAssertGreaterThanOrEqual(score, 0.9)
    }

    func testPagePictureReadsWell() async throws {
        let score = try await accuracy("page.png")
        XCTAssertGreaterThanOrEqual(score, 0.9)
    }

    func testARotatedPhotoReadsUpright() async throws {
        let p = try picture("exif-6.jpg")
        XCTAssertEqual(p.orientation, .right)
        let score = try await accuracy("exif-6.jpg")
        XCTAssertGreaterThanOrEqual(score, 0.9)
    }

    func testParagraphGapStartsABlock() async throws {
        let p = try picture("light.png")
        let blocks = try await VisionRecipeReader.blocks(in: p.image, orientation: p.orientation)
        XCTAssertEqual(blocks.count, 3, "\(blocks)")
        XCTAssertEqual(blocks.first?.first, "Lemon Garlic Chicken Thighs")
        XCTAssertEqual(blocks.dropFirst().first?.first, "Ingredients")
    }

    func testPicturesJoinInPickedOrder() async throws {
        let light = try picture("light.png")
        let dark = try picture("dark.png")
        let text = try await VisionRecipeReader.text(from: [(light.image, light.orientation),
                                                            (dark.image, dark.orientation)])
        let ref = try reference()
        XCTAssertGreaterThanOrEqual(PhotoRecipeText.wordAccuracy(reference: ref + "\n" + ref, read: text), 0.9)
    }

    func testPiecesOnOneRowAreOneLine() {
        let pieces = [
            VisionRecipeReader.Piece(text: "right", box: CGRect(x: 0.6, y: 0.80, width: 0.2, height: 0.04)),
            VisionRecipeReader.Piece(text: "left", box: CGRect(x: 0.1, y: 0.81, width: 0.2, height: 0.04)),
            VisionRecipeReader.Piece(text: "next", box: CGRect(x: 0.1, y: 0.75, width: 0.2, height: 0.04)),
            VisionRecipeReader.Piece(text: "apart", box: CGRect(x: 0.1, y: 0.50, width: 0.2, height: 0.04)),
        ]
        XCTAssertEqual(VisionRecipeReader.blocks(from: pieces), [["left right", "next"], ["apart"]])
        XCTAssertEqual(VisionRecipeReader.blocks(from: []), [])
    }

    func testNothingReadIsEmpty() async throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 400,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue))
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        let blank = try XCTUnwrap(ctx.makeImage())
        let text = try await VisionRecipeReader.text(from: [(blank, .up)])
        XCTAssertEqual(text, "")
    }
}
