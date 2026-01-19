import XCTest
@testable import SceneIR
@testable import CoreTypes

final class SceneIRValidatorTests: XCTestCase {

    // MARK: - Fixture Loading

    private func loadFixture(_ name: String) throws -> Data {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw NSError(domain: "TestError", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Fixture not found: \(name).json"
            ])
        }
        return try Data(contentsOf: url)
    }

    private func parseSceneIR(_ name: String) throws -> SceneIR {
        let data = try loadFixture(name)
        let decoder = JSONDecoder()
        return try decoder.decode(SceneIR.self, from: data)
    }

    // MARK: - Valid SceneIR Tests

    func testValidSceneIR() throws {
        let sceneIR = try parseSceneIR("valid_sceneir")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            break // Expected
        case .failure(let error):
            XCTFail("Expected valid sceneIR, got error: \(error)")
        }
    }

    // MARK: - Version Tests

    func testInvalidVersion() throws {
        let sceneIR = try parseSceneIR("invalid_version")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for invalid version")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("sceneir"))
            XCTAssertTrue(error.message.contains("version"))
        }
    }

    // MARK: - Requires Tests

    func testInvalidRequires() throws {
        let sceneIR = try parseSceneIR("invalid_requires")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for missing core.v1")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("sceneir"))
            XCTAssertTrue(error.message.contains("core.v1"))
        }
    }

    // MARK: - Canvas Tests

    func testInvalidCanvas() throws {
        let sceneIR = try parseSceneIR("invalid_canvas")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_PROFILE_UNSUPPORTED error for wrong canvas")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_PROFILE_UNSUPPORTED")
            XCTAssertTrue(error.message.contains("sceneir"))
            XCTAssertTrue(error.message.contains("1080"))
        }
    }

    func testInvalidFrameCount() throws {
        let sceneIR = try parseSceneIR("invalid_framecount")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for zero frameCount")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("sceneir"))
            XCTAssertTrue(error.message.contains("frameCount"))
        }
    }

    // MARK: - Node Tests

    func testDuplicateNodeId() throws {
        let sceneIR = try parseSceneIR("invalid_duplicate_node_id")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for duplicate node id")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("duplicate"))
            XCTAssertTrue(error.message.contains("node-1"))
        }
    }

    func testInvalidParentMissing() throws {
        let sceneIR = try parseSceneIR("invalid_parent_missing")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for missing parent")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("parent"))
            XCTAssertTrue(error.message.contains("non-existent"))
        }
    }

    func testInvalidInOutRange() throws {
        let sceneIR = try parseSceneIR("invalid_in_out_range")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for in > out")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("in"))
            XCTAssertTrue(error.message.contains("out"))
        }
    }

    /// PR#18: Test that in == out is now invalid (zero-duration nodes forbidden)
    func testInvalidInEqualOut() throws {
        let sceneIR = try parseSceneIR("invalid_in_equal_out")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for in == out")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("in"))
            XCTAssertTrue(error.message.contains("out"))
        }
    }

    // MARK: - RenderOrder Tests

    func testRenderOrderMissingId() throws {
        let sceneIR = try parseSceneIR("invalid_renderorder_missing_id")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for non-existent node in renderOrder")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("renderOrder"))
            XCTAssertTrue(error.message.contains("non-existent"))
        }
    }

    func testRenderOrderDuplicate() throws {
        let sceneIR = try parseSceneIR("invalid_renderorder_duplicate")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for duplicate in renderOrder")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("duplicate"))
            XCTAssertTrue(error.message.contains("renderOrder"))
        }
    }

    /// PR#22-fixup MUST-3: renderOrder should NOT contain non-renderable nodes (group, null)
    func testRenderOrderContainsNonRenderableNode() throws {
        let sceneIR = try parseSceneIR("invalid_renderorder_nonrenderable")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for non-renderable node in renderOrder")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("non-renderable"), "Error should mention 'non-renderable': \(error.message)")
            XCTAssertTrue(error.message.contains("root"), "Error should mention node id 'root': \(error.message)")
        }
    }

    /// PR#22-fixup MUST-3: renderOrder should contain ALL renderable nodes
    func testRenderOrderMissingRenderableNode() throws {
        let sceneIR = try parseSceneIR("invalid_renderorder_incomplete")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for incomplete renderOrder (missing renderable node)")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("missing"), "Error should mention 'missing': \(error.message)")
            XCTAssertTrue(error.message.contains("img-2"), "Error should mention missing node 'img-2': \(error.message)")
        }
    }

    // MARK: - Unknown Node Type (parsing error)

    func testUnknownNodeType() throws {
        do {
            _ = try parseSceneIR("invalid_unknown_ty")
            XCTFail("Expected parsing error for unknown node type")
        } catch {
            // Expected - unknown ty should fail at parsing (Codable level)
            XCTAssertTrue(true)
        }
    }

    // MARK: - Payload Required Tests

    func testImageMissingRes() throws {
        let sceneIR = try parseSceneIR("invalid_image_missing_res")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for image missing res")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("image"))
            XCTAssertTrue(error.message.contains("res"))
        }
    }

    func testPrecompMissingRef() throws {
        let sceneIR = try parseSceneIR("invalid_precomp_missing_ref")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for precomp missing ref")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("precomp"))
            XCTAssertTrue(error.message.contains("ref"))
        }
    }

    func testShapeMissingFill() throws {
        let sceneIR = try parseSceneIR("invalid_shape_missing_fill")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for shape missing fill")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("shape"))
            XCTAssertTrue(error.message.contains("fill"))
        }
    }

    func testShapeMissingPath() throws {
        let sceneIR = try parseSceneIR("invalid_shape_missing_path")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for shape missing path")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("shape"))
            XCTAssertTrue(error.message.contains("path"))
        }
    }

    func testValidShape() throws {
        let sceneIR = try parseSceneIR("valid_shape")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            break // Expected
        case .failure(let error):
            XCTFail("Expected valid shape, got error: \(error)")
        }
    }

    // MARK: - PR#18: Precomp Time Tests

    func testPrecompMissingTime() throws {
        let sceneIR = try parseSceneIR("invalid_precomp_missing_time")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for precomp missing time")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("precomp"))
            XCTAssertTrue(error.message.contains("time"))
        }
    }

    func testPrecompInvalidTime() throws {
        let sceneIR = try parseSceneIR("invalid_precomp_invalid_time")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for precomp with invalid time")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("precomp"))
            XCTAssertTrue(error.message.contains("time"))
        }
    }

    func testValidPrecomp() throws {
        let sceneIR = try parseSceneIR("valid_precomp")
        let result = SceneIRValidator.validate(sceneIR)

        switch result {
        case .success:
            break // Expected
        case .failure(let error):
            XCTFail("Expected valid precomp, got error: \(error)")
        }
    }

    // MARK: - Fixed Profile Constants Tests

    func testFixedProfileConstants() {
        XCTAssertEqual(SceneIRValidator.requiredVersion, 1)
        XCTAssertEqual(SceneIRValidator.requiredCapability, "core.v1")
        XCTAssertEqual(SceneIRValidator.requiredWidth, 1080)
        XCTAssertEqual(SceneIRValidator.requiredHeight, 1920)
        XCTAssertEqual(SceneIRValidator.requiredFPS, 30)
    }
}
