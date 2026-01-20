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

        // PR#22-fixup: Check renderOrder contains only renderable nodes (img_*)
        // NOT root or mb_* (they are non-renderable containers)
        XCTAssertFalse(sceneIR.renderOrder.contains("root"), "root should NOT be in renderOrder")
        XCTAssertFalse(sceneIR.renderOrder.contains("mb_block-high"), "mb_* should NOT be in renderOrder")
        XCTAssertFalse(sceneIR.renderOrder.contains("mb_block-low"), "mb_* should NOT be in renderOrder")
        XCTAssertTrue(sceneIR.renderOrder.contains("img_block-high"), "img_* should be in renderOrder")
        XCTAssertTrue(sceneIR.renderOrder.contains("img_block-low"), "img_* should be in renderOrder")
    }

    func testCompileTemplateToSceneIR_RenderOrderByZ() throws {
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // PR#22-fixup: renderOrder should be: img_block-low (z=10), img_block-high (z=20)
        // Only renderable nodes, sorted by z
        XCTAssertEqual(sceneIR.renderOrder.count, 2)
        XCTAssertEqual(sceneIR.renderOrder[0], "img_block-low")  // z=10 comes first
        XCTAssertEqual(sceneIR.renderOrder[1], "img_block-high") // z=20 comes second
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

    // MARK: - PR#7: Image Node Tests

    func testCompileTemplateToSceneIR_CreatesImageNodesForBlocks() throws {
        // PR#7: Each mediaBlock should have a corresponding img_* node
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Check img_block-high exists with correct parent
        let imgHigh = sceneIR.nodes.first { $0.id == "img_block-high" }
        XCTAssertNotNil(imgHigh, "img_block-high node should exist")
        XCTAssertEqual(imgHigh?.ty, .image)
        XCTAssertEqual(imgHigh?.parent, "mb_block-high")

        // Check img_block-low exists with correct parent
        let imgLow = sceneIR.nodes.first { $0.id == "img_block-low" }
        XCTAssertNotNil(imgLow, "img_block-low node should exist")
        XCTAssertEqual(imgLow?.ty, .image)
        XCTAssertEqual(imgLow?.parent, "mb_block-low")

        // Check image payload res matches resource key
        if case .image(let payload) = imgHigh?.payload {
            XCTAssertEqual(payload.res, "img_block-high")
        } else {
            XCTFail("img_block-high should have image payload")
        }

        if case .image(let payload) = imgLow?.payload {
            XCTAssertEqual(payload.res, "img_block-low")
        } else {
            XCTFail("img_block-low should have image payload")
        }
    }

    func testCompileTemplateToSceneIR_ImageResourcesPresent() throws {
        // PR#7: resources.images should contain entry for each block
        // PR#8: placeholder is now fixed 1000x1000
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Check resources.images exists
        XCTAssertNotNil(sceneIR.resources)
        XCTAssertNotNil(sceneIR.resources?.images)

        let images = sceneIR.resources?.images

        // Check img_block-high resource
        let imgHighRes = images?["img_block-high"]
        XCTAssertNotNil(imgHighRes, "img_block-high resource should exist")
        XCTAssertEqual(imgHighRes?.w, 1000) // PR#8: fixed placeholder size
        XCTAssertEqual(imgHighRes?.h, 1000) // PR#8: fixed placeholder size
        XCTAssertEqual(imgHighRes?.uri, "bundle://placeholder.png")
        XCTAssertEqual(imgHighRes?.cs, "srgb")
        XCTAssertEqual(imgHighRes?.alpha, "straight")

        // Check img_block-low resource
        let imgLowRes = images?["img_block-low"]
        XCTAssertNotNil(imgLowRes, "img_block-low resource should exist")
        XCTAssertEqual(imgLowRes?.w, 1000) // PR#8: fixed placeholder size
        XCTAssertEqual(imgLowRes?.h, 1000) // PR#8: fixed placeholder size
    }

    func testCompiledSceneIR_PassesValidator() throws {
        // PR#7: Compiled SceneIR should pass SceneIRValidator
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Validate the compiled SceneIR
        let result = SceneIRValidator.validate(sceneIR)
        switch result {
        case .success:
            break // Expected
        case .failure(let error):
            XCTFail("Compiled SceneIR should pass validation: \(error.category): \(error.message)")
        }
    }

    // MARK: - PR#8: Fit Scale Tests

    func testImageScaleContain_ComputedCorrectly() throws {
        // PR#8: contain scale = min(slotW/imgW, slotH/imgH)
        // slot 200x100, placeholder 1000x1000
        // scale = min(200/1000, 100/1000) = min(0.2, 0.1) = 0.1
        let data = try loadFixture("template_fit_contain")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        let scale = imgNode?.tr?.s?.v
        XCTAssertNotNil(scale)
        XCTAssertEqual(Double(scale?[0] ?? 0), 0.1, accuracy: 0.0001)
        XCTAssertEqual(Double(scale?[1] ?? 0), 0.1, accuracy: 0.0001)
    }

    func testImageScaleCover_ComputedCorrectly() throws {
        // PR#8: cover scale = max(slotW/imgW, slotH/imgH)
        // slot 200x100, placeholder 1000x1000
        // scale = max(200/1000, 100/1000) = max(0.2, 0.1) = 0.2
        let data = try loadFixture("template_fit_cover")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        let scale = imgNode?.tr?.s?.v
        XCTAssertNotNil(scale)
        XCTAssertEqual(Double(scale?[0] ?? 0), 0.2, accuracy: 0.0001)
        XCTAssertEqual(Double(scale?[1] ?? 0), 0.2, accuracy: 0.0001)
    }

    func testImageExtContainsSlotWH() throws {
        // PR#8: img_* node ext should contain slotW and slotH
        let data = try loadFixture("template_fit_contain")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        let ext = imgNode?.ext
        XCTAssertNotNil(ext)
        XCTAssertEqual(ext?["slotW"], "200")
        XCTAssertEqual(ext?["slotH"], "100")
    }

    // MARK: - PR#9: Anchor + Position Tests

    func testImageAnchorIsCenterOfPlaceholder() throws {
        // PR#9: img_* anchor should be center of placeholder (500, 500) for 1000x1000
        let data = try loadFixture("template_fit_contain")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        let anchor = imgNode?.tr?.a?.v
        XCTAssertNotNil(anchor)
        XCTAssertEqual(anchor?[0], 500) // imgW / 2 = 1000 / 2
        XCTAssertEqual(anchor?[1], 500) // imgH / 2 = 1000 / 2
    }

    func testImagePositionRemainsZero() throws {
        // PR#9: img_* position should remain [0, 0] in parent mb_* space
        let data = try loadFixture("template_fit_contain")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        let position = imgNode?.tr?.p?.v
        XCTAssertNotNil(position)
        XCTAssertEqual(position?[0], 0)
        XCTAssertEqual(position?[1], 0)
    }

    func testImageExtContainsSlotWHAndImgWH() throws {
        // PR#9: img_* ext should contain slotW, slotH, imgW, imgH
        let data = try loadFixture("template_fit_contain")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        let ext = imgNode?.ext
        XCTAssertNotNil(ext)
        XCTAssertEqual(ext?["slotW"], "200")
        XCTAssertEqual(ext?["slotH"], "100")
        XCTAssertEqual(ext?["imgW"], "1000")
        XCTAssertEqual(ext?["imgH"], "1000")
    }

    // MARK: - PR#20-fixup: Precomp Node + Ref Contract Tests

    func testPrecompNode_RefResolvesToPrecomps() throws {
        // PR#20-fixup MUST-1: precomp node ref == precompKey(animId) and resources.precomps[ref] exists
        let data = try loadFixture("template_z_order")
        let template = try JSONDecoder().decode(Template.self, from: data)

        // Create a mock compiled animation
        let mockAnimSceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 100, height: 100, fps: 30, frameCount: 30),
            nodes: [
                SceneIRNode(id: "root", ty: .group, in: 0, out: 30)
            ],
            renderOrder: ["root"],
            resources: nil
        )

        // Use animId from fixture (anim-low is bound to block-low)
        let compiledAnimations: [String: SceneIR] = ["anim-low": mockAnimSceneIR]

        // Compile with animations
        let result = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: compiledAnimations
        )

        guard case .success(let sceneIR) = result else {
            XCTFail("Compilation should succeed")
            return
        }

        // 1. Verify precomp node exists with expected id
        let pcNode = sceneIR.nodes.first { $0.id == "pc_block-low" }
        XCTAssertNotNil(pcNode, "Precomp node pc_block-low should exist")
        XCTAssertEqual(pcNode?.ty, .precomp)
        XCTAssertEqual(pcNode?.parent, "mb_block-low")

        // 2. Verify ref matches precompKey contract
        guard case .precomp(let payload) = pcNode?.payload else {
            XCTFail("pc_block-low should have precomp payload")
            return
        }
        let expectedRef = TemplateToSceneIRCompiler.precompKey(for: "anim-low")
        XCTAssertEqual(payload.ref, expectedRef, "Precomp ref should match precompKey(animId)")
        XCTAssertEqual(payload.ref, "anim_anim-low", "Precomp ref should be 'anim_anim-low'")

        // 3. Verify resources.precomps[ref] exists
        XCTAssertNotNil(sceneIR.resources?.precomps, "resources.precomps should exist")
        XCTAssertNotNil(sceneIR.resources?.precomps?[payload.ref], "resources.precomps[ref] should exist")

        // 4. Verify precomp node has time field (PR#18 requirement)
        XCTAssertNotNil(pcNode?.time, "Precomp node must have time field")
        XCTAssertEqual(pcNode?.time?.t, "float", "Precomp time must be float type")
        XCTAssertEqual(pcNode?.time?.v, 0, "Precomp time must be constant 0")
    }

    func testPrecompNode_OnlyCreatedForProvidedAnimations() throws {
        // PR#20-fixup: precomp node should only be created for animations in compiledAnimations
        let data = try loadFixture("template_z_order")
        let template = try JSONDecoder().decode(Template.self, from: data)

        // Compile WITHOUT any animations
        let result = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: [:]
        )

        guard case .success(let sceneIR) = result else {
            XCTFail("Compilation should succeed")
            return
        }

        // No precomp nodes should exist
        let pcNodes = sceneIR.nodes.filter { $0.ty == .precomp }
        XCTAssertEqual(pcNodes.count, 0, "No precomp nodes when compiledAnimations is empty")

        // resources.precomps should be nil
        XCTAssertNil(sceneIR.resources?.precomps, "resources.precomps should be nil when no animations")
    }

    // MARK: - PR#20-fixup2: durationFrames Contract Tests

    // MARK: - PR#21-fixup: Image Resource Contract Tests

    func testCompile_DeclaredImageNotLoaded_FailsWithResourceInvalid() throws {
        // PR#21-fixup MUST-5: If scene.resources.images declares imageId but loadedImages is empty,
        // compile() MUST return .failure(.resourceInvalid) - NOT silently use 1x1 fallback
        let data = try loadFixture("template_with_image")
        let template = try JSONDecoder().decode(Template.self, from: data)

        // Compile with EMPTY loadedImages (simulating broken pipeline)
        let result = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: [:],
            loadedImages: [:]  // <-- Contract violation: image declared but not loaded
        )

        // MUST fail with RESOURCE_INVALID
        guard case .failure(let error) = result else {
            XCTFail("Compile should fail when declared image is not in loadedImages")
            return
        }

        XCTAssertEqual(error.category, "RESOURCE_INVALID", "Error category should be RESOURCE_INVALID")
        XCTAssertTrue(error.message.contains("photo1"), "Error should mention imageId 'photo1'")
        XCTAssertTrue(error.message.contains("declared"), "Error should mention 'declared'")
        XCTAssertTrue(error.message.contains("scene-1"), "Error should mention sceneId")
    }

    func testSingleFrameDuration_PrecompNodeTimingValid() throws {
        // PR#20-fixup2: Edge case - durationFrames: 1 (minimum valid)
        // Ensures in=0, out=1 passes SceneIR validator (in < out)
        let data = try loadFixture("template_single_frame")
        let template = try JSONDecoder().decode(Template.self, from: data)

        // Create mock compiled animation
        let mockAnimSceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 100, height: 100, fps: 30, frameCount: 1),
            nodes: [
                SceneIRNode(id: "root", ty: .group, in: 0, out: 1)
            ],
            renderOrder: ["root"],
            resources: nil
        )

        let compiledAnimations: [String: SceneIR] = ["anim-1": mockAnimSceneIR]

        // Compile with animation
        let result = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: compiledAnimations
        )

        guard case .success(let sceneIR) = result else {
            XCTFail("Compilation should succeed for durationFrames=1")
            return
        }

        // 1. Verify canvas frameCount = 1
        XCTAssertEqual(sceneIR.canvas.frameCount, 1, "Canvas frameCount should be 1")

        // 2. Verify root node timing: in=0, out=1
        let rootNode = sceneIR.nodes.first { $0.id == "root" }
        XCTAssertNotNil(rootNode)
        XCTAssertEqual(rootNode?.in, 0, "Root node in should be 0")
        XCTAssertEqual(rootNode?.out, 1, "Root node out should be 1")

        // 3. Verify precomp node timing: in=0, out=1
        let pcNode = sceneIR.nodes.first { $0.id == "pc_block-1" }
        XCTAssertNotNil(pcNode, "Precomp node should exist")
        XCTAssertEqual(pcNode?.in, 0, "Precomp node in should be 0")
        XCTAssertEqual(pcNode?.out, 1, "Precomp node out should be 1")

        // 4. Verify mb_* node timing: in=0, out=1
        let mbNode = sceneIR.nodes.first { $0.id == "mb_block-1" }
        XCTAssertNotNil(mbNode)
        XCTAssertEqual(mbNode?.in, 0, "MediaBlock node in should be 0")
        XCTAssertEqual(mbNode?.out, 1, "MediaBlock node out should be 1")

        // 5. Verify SceneIR passes validator (in < out for all nodes)
        let validationResult = SceneIRValidator.validate(sceneIR)
        switch validationResult {
        case .success:
            break // Expected - PASS
        case .failure(let error):
            XCTFail("SceneIR should pass validation for durationFrames=1: \(error.category): \(error.message)")
        }
    }

    // MARK: - PR#22-fixup: RenderOrder Tests

    func testRenderOrder_ContainsRenderableNodesOnly() throws {
        // PR#22-fixup MUST-1: renderOrder should contain ONLY renderable nodes
        // root (group) and mb_* (null) should NOT be in renderOrder
        let data = try loadFixture("template_z_order")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Verify no non-renderable nodes in renderOrder
        for nodeId in sceneIR.renderOrder {
            let node = sceneIR.nodes.first { $0.id == nodeId }
            XCTAssertNotNil(node, "Node \(nodeId) in renderOrder should exist")
            XCTAssertTrue(
                node!.ty.isRenderable,
                "Node \(nodeId) in renderOrder should be renderable, got ty: \(node!.ty)"
            )
        }

        // Verify root and mb_* are NOT in renderOrder
        XCTAssertFalse(sceneIR.renderOrder.contains("root"), "root (group) should NOT be in renderOrder")
        XCTAssertFalse(sceneIR.renderOrder.contains("mb_block-low"), "mb_* (null) should NOT be in renderOrder")
        XCTAssertFalse(sceneIR.renderOrder.contains("mb_block-high"), "mb_* (null) should NOT be in renderOrder")
    }

    func testRenderOrder_IncludesImgAndPrecompForMediaBlock() throws {
        // PR#22-fixup MUST-2: renderOrder should include img_* and pc_* (if exists)
        // Using template_single_frame which has block-1 with anim-1 binding
        let data = try loadFixture("template_single_frame")
        let template = try JSONDecoder().decode(Template.self, from: data)

        // Create fake compiled animation matching the fixture's anim-1
        let fakeAnimSceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 1),
            nodes: [],
            renderOrder: [],
            resources: nil
        )

        let result = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: ["anim-1": fakeAnimSceneIR]
        )

        guard case .success(let sceneIR) = result else {
            XCTFail("Compile should succeed")
            return
        }

        // Verify img_block-1 is in renderOrder
        XCTAssertTrue(
            sceneIR.renderOrder.contains("img_block-1"),
            "img_block-1 should be in renderOrder"
        )

        // Verify pc_block-1 is in renderOrder (since we provided compiled animation)
        XCTAssertTrue(
            sceneIR.renderOrder.contains("pc_block-1"),
            "pc_block-1 should be in renderOrder when animation is compiled"
        )
    }

    func testRenderOrder_OrderWithinBlock_ImgBeforePrecomp() throws {
        // PR#22-fixup MUST-2: Within each block, img_* should come before pc_*
        // Using template_single_frame which has block-1 with anim-1 binding
        let data = try loadFixture("template_single_frame")
        let template = try JSONDecoder().decode(Template.self, from: data)

        // Create fake compiled animation matching the fixture's anim-1
        let fakeAnimSceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 1),
            nodes: [],
            renderOrder: [],
            resources: nil
        )

        let result = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: ["anim-1": fakeAnimSceneIR]
        )

        guard case .success(let sceneIR) = result else {
            XCTFail("Compile should succeed")
            return
        }

        // Find indices
        guard let imgIndex = sceneIR.renderOrder.firstIndex(of: "img_block-1"),
              let pcIndex = sceneIR.renderOrder.firstIndex(of: "pc_block-1") else {
            XCTFail("Both img_block-1 and pc_block-1 should be in renderOrder")
            return
        }

        // img should come before pc
        XCTAssertLessThan(
            imgIndex, pcIndex,
            "img_block-1 (index \(imgIndex)) should come before pc_block-1 (index \(pcIndex))"
        )
    }

    // MARK: - PR#25: cornerRadius → ext["slotR"]

    func testCornerRadius_AddsSlotRToExt() throws {
        let data = try loadFixture("template_corner_radius")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Find mb_block-1 node
        let mbNode = sceneIR.nodes.first { $0.id == "mb_block-1" }
        XCTAssertNotNil(mbNode, "mb_block-1 should exist")

        // Check ext["slotR"] = "20"
        let slotR = mbNode?.ext?["slotR"]
        XCTAssertNotNil(slotR, "ext should contain slotR")
        XCTAssertEqual(slotR, "20", "slotR should be 20")
    }

    func testCornerRadius_Zero_NoSlotRInExt() throws {
        // Use existing fixture without cornerRadius (defaults to 0)
        let data = try loadFixture("template_fit_cover")

        let sceneIR = try TemplateImporter.compileSceneIR(from: data)

        // Find mb_block-1 node
        let mbNode = sceneIR.nodes.first { $0.id == "mb_block-1" }
        XCTAssertNotNil(mbNode, "mb_block-1 should exist")

        // ext should NOT contain slotR when cornerRadius is 0
        let slotR = mbNode?.ext?["slotR"]
        XCTAssertNil(slotR, "ext should NOT contain slotR when cornerRadius is 0")
    }
}
