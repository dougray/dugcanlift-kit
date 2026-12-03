import XCTest
@testable import LiftReference

/// `data/splits.json`'s every exercise must be in the library verbatim, name
/// and equipment both: a starter routine whose names match nothing logs a
/// history that lines up with nothing. Equipment `""` is a library row with no
/// equipment; otherwise the file's word lowercased is the library's.
final class StarterSplitLibraryTests: XCTestCase {

    private struct File: Decodable {
        let routines: [Routine]
        struct Routine: Decodable { let folder, name: String; let exercises: [Exercise] }
        struct Exercise: Decodable { let name, equipment: String }
    }

    func testEveryStarterExerciseIsInTheLibrary() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("data/splits.json")
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        XCTAssertEqual(file.routines.count, 26)
        XCTAssertEqual(Set(file.routines.map(\.folder)).count, 12)

        let library = Set(try await ReferenceDatabase.shared.allExercises(limit: 100_000)
            .map { "\($0.name)|\(($0.equipment ?? "").lowercased())" })
        var checked = 0
        for routine in file.routines {
            for exercise in routine.exercises {
                checked += 1
                XCTAssertTrue(library.contains("\(exercise.name)|\(exercise.equipment.lowercased())"),
                              "\(routine.folder) / \(routine.name): \(exercise.name) (\(exercise.equipment))")
            }
        }
        XCTAssertEqual(checked, 131)
    }
}
