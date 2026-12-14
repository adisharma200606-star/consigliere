import Foundation
import XCTest
@testable import ConsigliereCore

/// The recipe that turns one uploaded picture into his frames. Swift only: it is drawing, not behaviour the
/// JavaScript reference defines.
final class CharacterRecipeTests: XCTestCase {

    func testEveryPoseFitsInsideTheMargin() {
        for pose in CharacterRecipe.idle + CharacterRecipe.fly {
            // A corner of the picture moves by about half its size times sin(tilt), plus the lift and squash.
            let tiltShift = 0.5 * sin(abs(pose.tilt) * .pi / 180)
            let squashShift = abs(pose.scaleX - 1) / 2
            XCTAssertLessThanOrEqual(pose.lift + tiltShift, CharacterRecipe.margin, "\(pose)")
            XCTAssertLessThanOrEqual(squashShift + tiltShift, CharacterRecipe.margin, "\(pose)")
        }
    }

    func testSquashKeepsTheArea() {
        for pose in CharacterRecipe.idle + CharacterRecipe.fly {
            XCTAssertEqual(pose.scaleX * pose.scaleY, 1, accuracy: 1e-9)
        }
    }

    func testFileNamesAreWhatTheLoaderReads() {
        XCTAssertEqual(CharacterRecipe.fileNames(),
                       ["idle_0.png", "idle_1.png", "idle_2.png", "idle_3.png", "fly_0.png", "fly_1.png", "fly_2.png", "fly_3.png"])
    }

    func testFolderNamesAreTidyAndNeverClash() {
        XCTAssertEqual(CharacterRecipe.folderName(for: "My Dog (1).JPG", taken: []), "my-dog-1")
        XCTAssertEqual(CharacterRecipe.folderName(for: "sticker.png", taken: ["sticker"]), "sticker-2")
        XCTAssertEqual(CharacterRecipe.folderName(for: "sticker.png", taken: ["sticker", "sticker-2"]), "sticker-3")
        XCTAssertEqual(CharacterRecipe.folderName(for: "😀.png", taken: []), "character")
        XCTAssertEqual(CharacterRecipe.folderName(for: "--a__b--.heic", taken: []), "a-b")
    }

    func testPixelLookUsesFewPixels() {
        XCTAssertLessThan(CharacterRecipe.frameSide(pixelLook: true), CharacterRecipe.frameSide(pixelLook: false))
    }
}
