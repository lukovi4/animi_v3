import XCTest
import Importer
import TemplateSpec
import SceneIR

/// PR#20: Smoke tests for template bundles (template.json + images/ + animations/)
final class TemplateRealInputsSmokeTests: XCTestCase {

    // MARK: - Helper

    /// Loads a file from a template bundle in RealInputs
    /// - Parameter path: Relative path like "template_pass/template.json" or "template_pass/animations/anim-1.json"
    private func loadRealInputFile(_ path: String) throws -> Data {
        // Split path into components
        let components = path.split(separator: "/").map(String.init)
        guard components.count >= 2 else {
            throw NSError(domain: "TemplateRealInputsSmokeTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid path: \(path)"
            ])
        }

        // Construct subdirectory and filename
        let filename = components.last!.replacingOccurrences(of: ".json", with: "")
        let subdirectory = "RealInputs/" + components.dropLast().joined(separator: "/")

        guard let url = Bundle.module.url(
            forResource: filename,
            withExtension: "json",
            subdirectory: subdirectory
        ) else {
            throw NSError(domain: "TemplateRealInputsSmokeTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "File not found: \(path) (subdirectory: \(subdirectory), filename: \(filename))"
            ])
        }
        return try Data(contentsOf: url)
    }

    // MARK: - Smoke Test: Full Pipeline

    /// PR#20: Run all template bundles through full pipeline
    func testAllTemplateRealInputs_FullPipeline() throws {
        // Load manifest from Bundle.module
        guard let manifestURL = Bundle.module.url(
            forResource: "manifest",
            withExtension: "json",
            subdirectory: "RealInputs"
        ) else {
            XCTFail("Could not find manifest.json in RealInputs")
            return
        }
        let manifestData = try Data(contentsOf: manifestURL)

        // Run all tests using TemplateSmokeRunner
        let results = TemplateSmokeRunner.runAll(manifestData: manifestData) { path in
            try self.loadRealInputFile(path)
        }

        // Check results
        for result in results {
            if !result.passed {
                if result.expected == "PASS" {
                    XCTFail("\(result.folder): Expected PASS but got FAIL at stage '\(result.stage.rawValue)' - \(result.errorCategory ?? "?"): \(result.errorMessage ?? "?")")
                } else {
                    XCTFail("\(result.folder): Expected FAIL but got PASS")
                }
            } else {
                // Log successful tests with stage info for diagnostics
                if result.stage != .success {
                    print("[\(result.folder)] Expected FAIL, failed at '\(result.stage.rawValue)': \(result.errorMessage ?? "no message")")
                }
            }
        }
    }

    // MARK: - Individual Tests

    /// PR#20: Test valid template with Lottie animation passes full pipeline
    func testTemplatePass_FullPipeline() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_pass",
            expect: "PASS",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Template should pass full pipeline")
        XCTAssertEqual(result.testResult.stage, .success, "Stage should be success")
        XCTAssertNotNil(result.template, "Template should be decoded")
        XCTAssertNotNil(result.sceneIR, "SceneIR should be compiled")
        XCTAssertNotNil(result.sceneIRJson, "SceneIR JSON should be generated")

        // Verify precomps are embedded
        XCTAssertNotNil(result.sceneIR?.resources?.precomps, "Precomps should be embedded")
        XCTAssertEqual(result.sceneIR?.resources?.precomps?.count, 1, "Should have 1 precomp (anim-1)")

        // Verify compiled animation exists
        XCTAssertEqual(result.compiledAnimations.count, 1, "Should have 1 compiled animation")
        XCTAssertNotNil(result.compiledAnimations["anim-1"], "Should have anim-1")
    }

    /// PR#20: Test template with missing Lottie file fails with ANIMATION_MISSING
    func testTemplateMissingLottie_FailsWithAnimationMissing() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_missing_lottie",
            expect: "FAIL",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Test expectation should pass (expected FAIL)")
        XCTAssertEqual(result.testResult.stage, .loadAnimation, "Should fail at load_animation stage")
        XCTAssertEqual(result.testResult.errorCategory, "ANIMATION_MISSING", "Should be ANIMATION_MISSING error")
        XCTAssertNotNil(result.template, "Template should be decoded before failure")
        XCTAssertNil(result.sceneIR, "SceneIR should not be compiled")
    }

    /// PR#20: Test template with Lottie containing markers fails with LOTTIE_UNSUPPORTED
    func testTemplateLottieMarkers_FailsWithLottieUnsupported() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_lottie_markers",
            expect: "FAIL",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Test expectation should pass (expected FAIL)")
        XCTAssertEqual(result.testResult.stage, .lottieValidate, "Should fail at lottie_validate stage")
        XCTAssertEqual(result.testResult.errorCategory, "LOTTIE_UNSUPPORTED", "Should be LOTTIE_UNSUPPORTED error")
        XCTAssertTrue(result.testResult.errorMessage?.contains("markers") ?? false, "Error should mention markers")
        XCTAssertNotNil(result.template, "Template should be decoded before failure")
        XCTAssertNil(result.sceneIR, "SceneIR should not be compiled")
    }
}
