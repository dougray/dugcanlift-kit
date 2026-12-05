import Foundation

/// The pure end of photo import, shared by every build: what the text read
/// from up to four pictures becomes before it lands in the caption editor's
/// box. The Kotlin kit's `PhotoRecipeText` and the web's `ocr/web/photo-text.js`
/// hold the same rules under the same names.
///
/// A picture is blocks; a block is lines. Each line is trimmed (the parsers'
/// whitespace set, JavaScript's `\s`); empty lines are dropped; a block's lines
/// join with a newline; blocks, and pictures, are separated by one blank line;
/// empty blocks and pictures are dropped. No cleaning heuristics: a
/// screenshot's "Like" or clock is the person's to delete in the box.
///
/// Reading never happens here. On iPhone it is `LiftPhotoText` (Vision); on
/// Android `:liftocr`; on the web Tesseract.js. The picture never leaves the
/// device and is never stored.
public enum PhotoRecipeText {

    /// The most pictures one import reads, in the order they were picked.
    public static let maxPictures = 4

    /// The text for the box. Empty only when every picture read as nothing,
    /// which is the one case the "Couldn't read any text" line is for.
    public static func join(_ pictures: [[[String]]]) -> String {
        pictures.flatMap(cleaned).map { $0.joined(separator: "\n") }.joined(separator: "\n\n")
    }

    /// One tall picture's strips back into its blocks. Strips overlap by a
    /// little, so a line cut across the seam can be read twice: a strip whose
    /// first line equals the previous strip's last line drops it, and the
    /// rest of that first block continues the previous block.
    public static func joinStrips(_ strips: [[[String]]]) -> [[String]] {
        var out: [[String]] = []
        for strip in strips {
            var blocks = cleaned(strip)
            if let last = out.last?.last, let first = blocks.first?.first, first == last {
                let rest = Array(blocks.removeFirst().dropFirst())
                out[out.count - 1].append(contentsOf: rest)
            }
            out.append(contentsOf: blocks)
        }
        return out
    }

    /// 1 − (word-level edit distance ÷ reference word count), words split on
    /// whitespace and compared lowercase, never below 0. The quality bar the
    /// readers are tested against (0.90 on the shared pictures).
    public static func wordAccuracy(reference: String, read: String) -> Double {
        let ref = wordsOf(reference)
        let got = wordsOf(read)
        if ref.isEmpty { return got.isEmpty ? 1 : 0 }
        var previous = Array(0...got.count)
        for (i, r) in ref.enumerated() {
            var row = [i + 1] + Array(repeating: 0, count: got.count)
            for (j, g) in got.enumerated() {
                row[j + 1] = min(previous[j + 1] + 1, row[j] + 1, previous[j] + (r == g ? 0 : 1))
            }
            previous = row
        }
        return max(0, 1 - Double(previous[got.count]) / Double(ref.count))
    }

    /// Lines trimmed, empty lines and empty blocks dropped.
    private static func cleaned(_ blocks: [[String]]) -> [[String]] {
        blocks.map { $0.map(IngredientParser.trimmedOfWhitespace).filter { !$0.isEmpty } }.filter { !$0.isEmpty }
    }

    private static func wordsOf(_ text: String) -> [String] {
        IngredientParser.normalizingWhitespace(text).lowercased().split(separator: " ").map(String.init)
    }
}
