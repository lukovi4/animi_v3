import XCTest
@testable import Importer
@testable import SceneIR
@testable import TemplateSpec
@testable import CoreTypes

final class TemplateToSceneIRCompilerTests: XCTestCase {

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

    // MARK: - Valid Compilation Tests

    func testCompileTemplateToSceneIR_Valid() throws {
        // Use our own fixture
        let data = try loadFixture("template_z_order")

        // Compile
        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Validate - should pass SceneIRValidator
        let validationResult = SceneIRValidator.validate(sceneIR)
        switch validationResult {
        case .success:
            break // Expected
        case .failure(let error):
            XCTFail("SceneIR validation failed: \(error)")
        }

        // Check root node exists
        let rootNode = sceneIR.nodes.first { $0.id == "root" }
        XCTAssertNotNil(rootNode)
        XCTAssertEqual(rootNode?.ty, .group)
        XCTAssertEqual(rootNode?.in, 0)
        XCTAssertEqual(rootNode?.out, 300)

        // Check mb_* nodes count matches mediaBlocks count
        let mbNodes = sceneIR.nodes.filter { $0.id.hasPrefix("mb_") }
        XCTAssertEqual(mbNodes.count, 2) // block-high and block-low

        // Check renderOrder contains root and all mb_*
        XCTAssertTrue(sceneIR.renderOrder.contains("root"))
        XCTAssertTrue(sceneIR.renderOrder.contains("mb_block-high"))
        XCTAssertTrue(sceneIR.renderOrder.contains("mb_block-low"))
    }

    func testCompileTemplateToSceneIR_RenderOrderByZ() throws {
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // renderOrder should be: root, mb_block-low (z=10), mb_block-high (z=20)
        XCTAssertEqual(sceneIR.renderOrder.count, 3)
        XCTAssertEqual(sceneIR.renderOrder[0], "root")
        XCTAssertEqual(sceneIR.renderOrder[1], "mb_block-low")  // z=10 comes first
        XCTAssertEqual(sceneIR.renderOrder[2], "mb_block-high") // z=20 comes second
    }

    func testCompileTemplateToSceneIR_SceneNotFound() throws {
        let data = try loadFixture("template_z_order")

        do {
            _ = try TemplateImporter.compileSceneIR(from: data, sceneId: "non-existent-scene")
            XCTFail("Expected error for non-existent scene")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("not found"))
            XCTAssertTrue(error.message.contains("non-existent-scene"))
        }
    }

    // MARK: - Transform Tests

    func testCompileTemplateToSceneIR_TransformFromSlotRect() throws {
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Find mb_block-low node (slotRect: x=100, y=100, w=200, h=200)
        let blockLowNode = sceneIR.nodes.first { $0.id == "mb_block-low" }
        XCTAssertNotNil(blockLowNode)

        // Position should be center of slotRect: (100 + 200/2, 100 + 200/2) = (200, 200)
        let position = blockLowNode?.tr?.p?.v
        XCTAssertNotNil(position)
        XCTAssertEqual(position?[0], 200) // x center
        XCTAssertEqual(position?[1], 200) // y center

        // Scale should be [1, 1]
        let scale = blockLowNode?.tr?.s?.v
        XCTAssertEqual(scale, [1, 1])

        // Rotation should be 0
        let rotation = blockLowNode?.tr?.r?.v
        XCTAssertEqual(rotation, 0)

        // Opacity should be 1
        let opacity = blockLowNode?.tr?.o?.v
        XCTAssertEqual(opacity, 1)
    }

    // MARK: - Ext Tests

    func testCompileTemplateToSceneIR_ExtSlotRect() throws {
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Find mb_block-low node (slotRect: x=100, y=100, w=200, h=200)
        let blockLowNode = sceneIR.nodes.first { $0.id == "mb_block-low" }
        XCTAssertNotNil(blockLowNode)

        // Check ext contains slotX, slotY, slotW, slotH
        let ext = blockLowNode?.ext
        XCTAssertNotNil(ext)
        XCTAssertEqual(ext?["slotX"], "100")
        XCTAssertEqual(ext?["slotY"], "100")
        XCTAssertEqual(ext?["slotW"], "200")
        XCTAssertEqual(ext?["slotH"], "200")
    }

    // MARK: - Canvas Tests

    func testCompileTemplateToSceneIR_Canvas() throws {
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        XCTAssertEqual(sceneIR.canvas.width, 1080)
        XCTAssertEqual(sceneIR.canvas.height, 1920)
        XCTAssertEqual(sceneIR.canvas.fps, 30)
        XCTAssertEqual(sceneIR.canvas.frameCount, 300)
    }

    // MARK: - Error Category Tests

    func testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid() throws {
        // Empty scenes should return TEMPLATE_INVALID, not COMPILE_FAILED
        // Note: TemplateValidator catches this first with "scenes must not be empty"
        let data = try loadFixture("template_empty_scenes")

        do {
            _ = try TemplateImporter.compileSceneIR(from: data)
            XCTFail("Expected error for empty scenes")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
        }
    }

    // MARK: - PR#4: AnimId Tests

    func testCompileTemplateToSceneIR_ExtAnimIdApplied() throws {
        // PR#4: animId should be added to ext from selected animation configuration
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Find mb_block-low node - should have animId = "anim-low"
        let blockLowNode = sceneIR.nodes.first { $0.id == "mb_block-low" }
        XCTAssertNotNil(blockLowNode)
        XCTAssertEqual(blockLowNode?.ext?["animId"], "anim-low")

        // Find mb_block-high node - should have animId = "anim-high"
        let blockHighNode = sceneIR.nodes.first { $0.id == "mb_block-high" }
        XCTAssertNotNil(blockHighNode)
        XCTAssertEqual(blockHighNode?.ext?["animId"], "anim-high")
    }

    func testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId() throws {
        // PR#4: ext should contain both slotX/Y/W/H and animId
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Find mb_block-low node (slotRect: x=100, y=100, w=200, h=200, animId: anim-low)
        let blockLowNode = sceneIR.nodes.first { $0.id == "mb_block-low" }
        XCTAssertNotNil(blockLowNode)

        let ext = blockLowNode?.ext
        XCTAssertNotNil(ext)

        // Should have all 5 keys
        XCTAssertEqual(ext?["slotX"], "100")
        XCTAssertEqual(ext?["slotY"], "100")
        XCTAssertEqual(ext?["slotW"], "200")
        XCTAssertEqual(ext?["slotH"], "200")
        XCTAssertEqual(ext?["animId"], "anim-low")
    }

    // MARK: - PR#6: Binding Error Tests

    func testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid() throws {
        // PR#6: missing selected config should return BINDING_INVALID
        let data = try loadFixture("template_missing_selected_config")

        do {
            _ = try TemplateImporter.compileSceneIR(from: data)
            XCTFail("Expected error for missing selected config")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "BINDING_INVALID")
            // Message should contain info about the missing config
            XCTAssertTrue(
                error.message.contains("does-not-exist") ||
                error.message.contains("selected") ||
                error.message.contains("configuration"),
                "Error message should mention the missing config: \(error.message)"
            )
        }
    }

    func testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid() throws {
        // PR#6: missing binding for mediaBlock should return BINDING_INVALID
        let data = try loadFixture("template_missing_binding")

        do {
            _ = try TemplateImporter.compileSceneIR(from: data)
            XCTFail("Expected error for missing binding")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "BINDING_INVALID")
            // Message should contain info about the missing binding
            XCTAssertTrue(
                error.message.contains("block-2") ||
                error.message.contains("missing") ||
                error.message.contains("binding"),
                "Error message should mention the missing binding: \(error.message)"
            )
        }
    }
}
