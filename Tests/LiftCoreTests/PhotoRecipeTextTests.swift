import XCTest
@testable import LiftCore

/// The join rule. The same names are in the Kotlin kit's PhotoRecipeTextTest
/// and the web's photo-text.test.mjs.
final class PhotoRecipeTextTests: XCTestCase {

    func testLinesAreTrimmedAndBlocksSeparatedByABlankLine() {
        XCTAssertEqual(PhotoRecipeText.join([[["  2 eggs ", ""], ["Mix well"]]]), "2 eggs\n\nMix well")
    }

    func testPicturesJoinInOrder() {
        XCTAssertEqual(PhotoRecipeText.join([[["Pancakes", "Serves 2"]], [["2 eggs"], ["Whisk"]]]),
                       "Pancakes\nServes 2\n\n2 eggs\n\nWhisk")
    }

    func testOnlyAllEmptyIsAFailure() {
        XCTAssertEqual(PhotoRecipeText.join([[[" "]], [["Serves 4"]]]), "Serves 4")
        XCTAssertEqual(PhotoRecipeText.join([[[""]], []]), "")
        XCTAssertEqual(PhotoRecipeText.join([]), "")
    }

    func testATallScreenshotIsReadInStrips() {
        XCTAssertEqual(PhotoRecipeText.joinStrips([[["a", "b"]], [["b", "c"]]]), [["a", "b", "c"]])
        XCTAssertEqual(PhotoRecipeText.joinStrips([[["a"]], [["c"]]]), [["a"], ["c"]])
        XCTAssertEqual(PhotoRecipeText.joinStrips([[["a", "b "]], [[" b"], ["c"]]]), [["a", "b"], ["c"]])
        XCTAssertEqual(PhotoRecipeText.joinStrips([[["a"]], [[""]], [["a"]]]), [["a"]])
    }

    func testWordAccuracy() {
        let ten = "one two three four five six seven eight nine ten"
        XCTAssertEqual(PhotoRecipeText.wordAccuracy(reference: ten, read: ten), 1)
        XCTAssertEqual(PhotoRecipeText.wordAccuracy(reference: ten, read: ten.replacingOccurrences(of: "six", with: "sx")),
                       0.9, accuracy: 1e-12)
        XCTAssertEqual(PhotoRecipeText.wordAccuracy(reference: "Mix Well", read: "mix\nwell"), 1)
        XCTAssertEqual(PhotoRecipeText.wordAccuracy(reference: "a b", read: "x y z w v"), 0)
        XCTAssertEqual(PhotoRecipeText.wordAccuracy(reference: "", read: ""), 1)
    }

    func testMaxPictures() {
        XCTAssertEqual(PhotoRecipeText.maxPictures, 4)
    }
}
