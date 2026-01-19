import XCTest
import Importer
import TemplateSpec
import SceneIR

/// PR#20: Smoke tests for template bundles (template.json + images/ + animations/)
final class TemplateRealInputsSmokeTests: XCTestCase {

    // MARK: - Helper

    /// Loads a file from a template bundle in RealInputs
    /// - Parameter path: Relative path like "template_pass/template.json" or "template_pass/images/ok.png"
    /// PR#21: Updated to support any file extension (not just .json)
    private func loadRealInputFile(_ path: String) throws -> Data {
        // Split path into components
        let components = path.split(separator: "/").map(String.init)
        guard components.count >= 2 else {
            throw NSError(domain: "TemplateRealInputsSmokeTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid path: \(path)"
            ])
        }

        // Get filename with extension
        let fullFilename = components.last!
        let subdirectory = "RealInputs/" + components.dropLast().joined(separator: "/")

        // Split filename into name and extension
        let (name, ext) = splitFilename(fullFilename)

        guard let url = Bundle.module.url(
            forResource: name,
            withExtension: ext,
            subdirectory: subdirectory
        ) else {
            throw NSError(domain: "TemplateRealInputsSmokeTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "File not found: \(path) (subdirectory: \(subdirectory), name: \(name), ext: \(ext ?? "nil"))"
            ])
        }
        return try Data(contentsOf: url)
    }

    /// PR#21: Split filename into name and extension
    private func splitFilename(_ filename: String) -> (name: String, ext: String?) {
        guard let lastDot = filename.lastIndex(of: ".") else {
            return (filename, nil)
        }
        let name = String(filename[..<lastDot])
        let ext = String(filename[filename.index(after: lastDot)...])
        return (name, ext.isEmpty ? nil : ext)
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

    /// PR#22-fixup REGRESSION: renderOrder must contain img_block-1 (not just root/mb_*)
    /// This is the bug that caused user photos to not appear: img_* nodes were missing from renderOrder
    func testTemplatePass_RenderOrderContainsImgBlock() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_pass",
            expect: "PASS",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Template should pass")
        guard let sceneIR = result.sceneIR else {
            XCTFail("SceneIR should exist")
            return
        }

        // PR#22-fixup: The root cause was img_block-1 missing from renderOrder
        // This caused user photos to never appear in preview (PreviewCanvas only draws nodes in renderOrder)
        XCTAssertTrue(
            sceneIR.renderOrder.contains("img_block-1"),
            "renderOrder MUST contain img_block-1 - this was the root cause of PR#22 photo not appearing bug. " +
            "Actual renderOrder: \(sceneIR.renderOrder)"
        )

        // Also verify precomp is in renderOrder (since template_pass has animation)
        XCTAssertTrue(
            sceneIR.renderOrder.contains("pc_block-1"),
            "renderOrder should contain pc_block-1 for animation. Actual: \(sceneIR.renderOrder)"
        )

        // Verify non-renderable nodes are NOT in renderOrder
        XCTAssertFalse(
            sceneIR.renderOrder.contains("root"),
            "root (group) should NOT be in renderOrder - groups are non-renderable"
        )
        XCTAssertFalse(
            sceneIR.renderOrder.contains("mb_block-1"),
            "mb_block-1 (null) should NOT be in renderOrder - null nodes are non-renderable"
        )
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

    // MARK: - PR#21: Image Loading Tests

    /// PR#21: Test template with valid PNG image passes full pipeline
    func testTemplateWithImage_Pass() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_with_image_pass",
            expect: "PASS",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Template with valid image should pass")
        XCTAssertEqual(result.testResult.stage, .success, "Stage should be success")
        XCTAssertNotNil(result.template, "Template should be decoded")
        XCTAssertNotNil(result.sceneIR, "SceneIR should be compiled")

        // Verify image resource is in SceneIR
        XCTAssertNotNil(result.sceneIR?.resources?.images, "SceneIR should have images")
        XCTAssertNotNil(result.sceneIR?.resources?.images?["photo1"], "Should have photo1 resource")

        // Verify image info was loaded
        XCTAssertEqual(result.loadedImages.count, 1, "Should have 1 loaded image")
        XCTAssertNotNil(result.loadedImages["photo1"], "Should have photo1 info")
        XCTAssertEqual(result.loadedImages["photo1"]?.width, 1, "Image width should be 1")
        XCTAssertEqual(result.loadedImages["photo1"]?.height, 1, "Image height should be 1")
    }

    /// PR#21: Test template with missing image fails with RESOURCE_MISSING at load_image stage
    func testTemplateMissingImage_FailsWithResourceMissing() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_missing_image_fail",
            expect: "FAIL",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Test expectation should pass (expected FAIL)")
        XCTAssertEqual(result.testResult.stage, .loadImage, "Should fail at load_image stage")
        XCTAssertEqual(result.testResult.errorCategory, "RESOURCE_MISSING", "Should be RESOURCE_MISSING error")
        XCTAssertTrue(result.testResult.errorMessage?.contains("missing.png") ?? false, "Error should mention missing.png")
        XCTAssertNotNil(result.template, "Template should be decoded before failure")
        XCTAssertNil(result.sceneIR, "SceneIR should not be compiled")
    }

    /// PR#21: Test template with invalid image file fails with RESOURCE_INVALID at load_image stage
    func testTemplateInvalidImage_FailsWithResourceInvalid() throws {
        let result = TemplateSmokeRunner.runSingleDetailed(
            folder: "template_invalid_image_fail",
            expect: "FAIL",
            loadFile: loadRealInputFile
        )

        XCTAssertTrue(result.testResult.passed, "Test expectation should pass (expected FAIL)")
        XCTAssertEqual(result.testResult.stage, .loadImage, "Should fail at load_image stage")
        XCTAssertEqual(result.testResult.errorCategory, "RESOURCE_INVALID", "Should be RESOURCE_INVALID error")
        XCTAssertTrue(result.testResult.errorMessage?.contains("bad.png") ?? false, "Error should mention bad.png")
        XCTAssertNotNil(result.template, "Template should be decoded before failure")
        XCTAssertNil(result.sceneIR, "SceneIR should not be compiled")
    }
}
