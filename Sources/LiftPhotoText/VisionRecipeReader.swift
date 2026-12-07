import CoreGraphics
import Foundation
import ImageIO
import LiftCore
import Vision

/// Reads the text in a picture on the device, with Apple's Vision, for photo
/// import on iPhone. No network, no entitlement, no permission: the picture
/// comes from PhotosPicker, is read in memory, and is dropped when the read
/// returns. Never stored, never sent.
///
/// Apps only. A widget, a share extension and a watch never link this
/// product (Vision is heavy, and none of them imports a recipe).
///
/// Vision reads the picture as it is: the preparation recipe in
/// `ocr/PREPARATION.md` is for Tesseract on Android and the web.
public enum VisionRecipeReader {

    public enum ReadError: Error {
        case unreadableImage
    }

    /// A picture's data decoded for reading, with the orientation its EXIF
    /// states (`.up` when it states none).
    public static func image(from data: Data) -> (image: CGImage, orientation: CGImagePropertyOrientation)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let raw = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        return (image, CGImagePropertyOrientation(rawValue: raw) ?? .up)
    }

    /// One picture's text as blocks of lines, top to bottom. Pieces Vision
    /// finds side by side on one row are one line, left to right. A new block
    /// starts when the gap above a line is more than the median line height.
    public static func blocks(in image: CGImage,
                              orientation: CGImagePropertyOrientation = .up) async throws -> [[String]] {
        let observations = try await recognize(image, orientation: orientation)
        return blocks(from: observations.compactMap { observation in
            observation.topCandidates(1).first.map { Piece(text: $0.string, box: observation.boundingBox) }
        })
    }

    /// Up to `PhotoRecipeText.maxPictures` pictures, read in order and joined
    /// by `PhotoRecipeText.join`. Empty when nothing was read.
    public static func text(from images: [(CGImage, CGImagePropertyOrientation)]) async throws -> String {
        var pictures: [[[String]]] = []
        for (image, orientation) in images.prefix(PhotoRecipeText.maxPictures) {
            pictures.append(try await blocks(in: image, orientation: orientation))
        }
        return PhotoRecipeText.join(pictures)
    }

    // MARK: - Internals

    /// A recognized piece of text and its box, in Vision's normalized space
    /// (origin bottom left, the picture already upright).
    struct Piece {
        let text: String
        let box: CGRect
    }

    static func blocks(from pieces: [Piece]) -> [[String]] {
        guard !pieces.isEmpty else { return [] }
        let heights = pieces.map(\.box.height).sorted()
        let median = heights[heights.count / 2]

        // Rows: top to bottom; a piece whose middle sits within half a line
        // of a row's middle joins it.
        var rows: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let last = rows.last?.first, abs(last.box.midY - piece.box.midY) < median / 2 {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }

        var out: [[String]] = []
        var previousBottom: CGFloat?
        for row in rows {
            let top = row.map(\.box.maxY).max() ?? 0
            let bottom = row.map(\.box.minY).min() ?? 0
            let line = row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
            if let previousBottom, previousBottom - top <= median, !out.isEmpty {
                out[out.count - 1].append(line)
            } else {
                out.append([line])
            }
            previousBottom = bottom
        }
        return out
    }

    private static func recognize(_ image: CGImage,
                                  orientation: CGImagePropertyOrientation) async throws -> [VNRecognizedTextObservation] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
                do {
                    try handler.perform([request])
                    continuation.resume(returning: request.results ?? [])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
