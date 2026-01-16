import XCTest
import Foundation
@testable import LottieImport
@testable import SceneIR

/// PR#12: Smoke tests that run real Lottie files through the full pipeline.
/// Uses SmokeRunner from LottieImport module for actual pipeline execution.
final class RealInputsSmokeTests: XCTestCase {

    // MARK: - Smoke Test: Full Pipeline

    func testAllRealInputs_FullPipeline() throws {
        // Load manifest from Bundle.module
        guard let manifestURL = Bundle.module.url(forResource: "manifest", withExtension: "json", subdirectory: "RealInputs") else {
            XCTFail("Could not find manifest.json in RealInputs")
            return
        }
        let manifestData = try Data(contentsOf: manifestURL)

        // Run all tests using SmokeRunner
        let results = SmokeRunner.runAll(manifestData: manifestData) { filename in
            guard let url = Bundle.module.url(
                forResource: filename.replacingOccurrences(of: ".json", with: ""),
                withExtension: "json",
                subdirectory: "RealInputs"
            ) else {
                throw NSError(domain: "RealInputsSmokeTests", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "File not found: \(filename)"
                ])
            }
            return try Data(contentsOf: url)
        }

        // Check results
        for result in results {
            if !result.passed {
                if result.expected == "PASS" {
                    XCTFail("\(result.file): Expected PASS but got FAIL at stage '\(result.stage.rawValue)' - \(result.errorCategory ?? "?"): \(result.errorMessage ?? "?")")
                } else {
                    XCTFail("\(result.file): Expected FAIL but got PASS")
                }
            } else {
                // Log successful tests with stage info for diagnostics
                if result.stage != .success {
                    print("[\(result.file)] Expected FAIL, failed at '\(result.stage.rawValue)': \(result.errorMessage ?? "no message")")
                }
            }
        }
    }
}
