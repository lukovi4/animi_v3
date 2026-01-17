import XCTest
import Foundation
@testable import LottieImport
@testable import SceneIR

/// PR#12: Smoke tests that run real Lottie files through the full pipeline.
/// Uses SmokeRunner from LottieImport module for actual pipeline execution.
final class RealInputsSmokeTests: XCTestCase {

    // MARK: - Helper

    private func loadRealInput(_ filename: String) throws -> Data {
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

    // MARK: - PR#16: Detailed Results Tests

    /// Test runSingleDetailed returns sceneIR and sceneIRJson for minimal_pass.json
    func testRunSingleDetailed_MinimalPass_ReturnsSceneIR() throws {
        let result = SmokeRunner.runSingleDetailed(
            file: "minimal_pass.json",
            expect: "PASS",
            loadFile: loadRealInput
        )

        // Test result should pass
        XCTAssertEqual(result.testResult.stage, .success, "minimal_pass.json should succeed")
        XCTAssertTrue(result.testResult.passed, "Test should pass")

        // SceneIR should be present
        XCTAssertNotNil(result.sceneIR, "sceneIR should not be nil")
        XCTAssertNotNil(result.sceneIRJson, "sceneIRJson should not be nil")
        XCTAssertNil(result.encodeErrorMessage, "No encode error expected")

        // Lottie should be present
        XCTAssertNotNil(result.lottie, "lottie should not be nil")

        // Node tree helpers should be populated
        XCTAssertFalse(result.nodeIndex.isEmpty, "nodeIndex should not be empty")
        XCTAssertFalse(result.rootNodes.isEmpty, "rootNodes should not be empty")
    }

    /// Test runSingleDetailed returns sceneIR for real_4.json (after PR#15 clamp fix)
    func testRunSingleDetailed_Real4_ReturnsSceneIR() throws {
        let result = SmokeRunner.runSingleDetailed(
            file: "real_4.json",
            expect: "PASS",
            loadFile: loadRealInput
        )

        // After PR#15, real_4.json should PASS
        XCTAssertEqual(result.testResult.stage, .success, "real_4.json should succeed after PR#15 clamp fix")
        XCTAssertTrue(result.testResult.passed, "Test should pass")

        // SceneIR should be present
        XCTAssertNotNil(result.sceneIR, "sceneIR should not be nil")
        XCTAssertNotNil(result.sceneIRJson, "sceneIRJson should not be nil")

        // Node tree should have multiple nodes
        XCTAssertGreaterThan(result.nodeIndex.count, 1, "real_4 should have multiple nodes")
    }

    /// Test that sceneIRJson is valid JSON and contains expected keys
    func testRunSingleDetailed_SceneIRJson_IsValidJSON() throws {
        let result = SmokeRunner.runSingleDetailed(
            file: "minimal_pass.json",
            expect: "PASS",
            loadFile: loadRealInput
        )

        guard let jsonString = result.sceneIRJson else {
            XCTFail("sceneIRJson should not be nil")
            return
        }

        // Should be valid JSON
        guard let jsonData = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            XCTFail("sceneIRJson should be valid JSON")
            return
        }

        // Should contain expected keys
        XCTAssertNotNil(json["version"], "JSON should have version")
        XCTAssertNotNil(json["canvas"], "JSON should have canvas")
        XCTAssertNotNil(json["nodes"], "JSON should have nodes")
        XCTAssertNotNil(json["renderOrder"], "JSON should have renderOrder")
    }
}
