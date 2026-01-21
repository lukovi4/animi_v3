import XCTest
@testable import LottieImport
@testable import SceneIR
@testable import CoreTypes

final class LottieImportTests: XCTestCase {

    // MARK: - Helper

    private func loadFixture(_ name: String) throws -> Data {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw NSError(domain: "LottieImportTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Fixture not found: \(name)"])
        }
        return try Data(contentsOf: url)
    }

    private func loadLottie(_ name: String) throws -> LottieAnimation {
        let data = try loadFixture(name)
        return try JSONDecoder().decode(LottieAnimation.self, from: data)
    }

    // MARK: - Parsing Tests

    func testParseLottie_ValidImage() throws {
        let animation = try loadLottie("lottie_valid_image")

        XCTAssertEqual(animation.fr, 30)
        XCTAssertEqual(animation.ip, 0)
        XCTAssertEqual(animation.op, 90)
        XCTAssertEqual(animation.w, 1080)
        XCTAssertEqual(animation.h, 1920)
        XCTAssertEqual(animation.layers.count, 1)
        XCTAssertEqual(animation.layers.first?.ty, .image)
        XCTAssertEqual(animation.layers.first?.ind, 1)
        XCTAssertEqual(animation.layers.first?.refId, "img_001")
        XCTAssertEqual(animation.assets?.count, 1)
    }

    func testParseLottie_ShapeLayer() throws {
        let animation = try loadLottie("lottie_shape_layer")

        XCTAssertEqual(animation.layers.count, 1)
        XCTAssertEqual(animation.layers.first?.ty, .shape)
        XCTAssertNotNil(animation.layers.first?.shapes)
    }

    func testParseLottie_WithParent() throws {
        let animation = try loadLottie("lottie_with_parent")

        XCTAssertEqual(animation.layers.count, 2)

        let parentLayer = animation.layers.first { $0.ind == 1 }
        let childLayer = animation.layers.first { $0.ind == 2 }

        XCTAssertNil(parentLayer?.parent)
        XCTAssertEqual(childLayer?.parent, 1)
    }

    // MARK: - Validator Tests

    func testValidateLottie_ValidImage_Success() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieValidator.validate(animation)

        guard case .success = result else {
            XCTFail("Expected success")
            return
        }
    }

    func testValidateLottie_InvalidFPS_ReturnsAnimationInvalid() throws {
        let animation = try loadLottie("lottie_invalid_fps")
        let result = LottieValidator.validate(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure")
            return
        }

        XCTAssertEqual(error.category, "ANIMATION_INVALID")
        XCTAssertTrue(error.message.contains("fps"))
    }

    func testValidateLottie_MissingInd_ReturnsAnimationInvalid() throws {
        let animation = try loadLottie("lottie_missing_ind")
        let result = LottieValidator.validate(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure")
            return
        }

        XCTAssertEqual(error.category, "ANIMATION_INVALID")
        XCTAssertTrue(error.message.contains("ind"))
    }

    func testValidateLottie_WithMarkers_ReturnsLottieUnsupported() throws {
        let animation = try loadLottie("lottie_with_markers")
        let result = LottieValidator.validate(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure")
            return
        }

        XCTAssertEqual(error.category, "LOTTIE_UNSUPPORTED")
        XCTAssertTrue(error.message.contains("markers"))
    }

    func testValidateLottie_ForbiddenBlendMode_ReturnsLottieUnsupported() throws {
        let animation = try loadLottie("lottie_forbidden_blend_mode")
        let result = LottieValidator.validate(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure")
            return
        }

        XCTAssertEqual(error.category, "LOTTIE_UNSUPPORTED")
        XCTAssertTrue(error.message.contains("blend mode"))
    }

    func testValidateLottie_WithMask_Success() throws {
        let animation = try loadLottie("lottie_with_mask")
        let result = LottieValidator.validate(animation)

        guard case .success = result else {
            XCTFail("Expected success")
            return
        }
    }

    // MARK: - Compiler Tests

    func testCompileLottie_ValidImage_Success() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        XCTAssertEqual(sceneIR.version, 1)
        XCTAssertEqual(sceneIR.canvas.width, 1080)
        XCTAssertEqual(sceneIR.canvas.height, 1920)
        XCTAssertEqual(sceneIR.canvas.fps, 30)
        XCTAssertEqual(sceneIR.canvas.frameCount, 90)
    }

    func testCompileLottie_NodeIdFormat() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        // Node ID should be l_<ind>
        XCTAssertTrue(sceneIR.nodes.allSatisfy { $0.id.hasPrefix("l_") })
        XCTAssertTrue(sceneIR.nodes.contains { $0.id == "l_1" })
    }

    func testCompileLottie_ParentMapping() throws {
        let animation = try loadLottie("lottie_with_parent")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        // Find child node (ind=2, parent=1)
        let childNode = sceneIR.nodes.first { $0.id == "l_2" }
        XCTAssertNotNil(childNode)
        XCTAssertEqual(childNode?.parent, "l_1")

        // Find parent node (ind=1, no parent)
        let parentNode = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(parentNode)
        XCTAssertNil(parentNode?.parent)
    }

    func testCompileLottie_TransformConversion() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        let node = sceneIR.nodes.first { $0.ty == .image }
        XCTAssertNotNil(node?.tr)

        // Position should be preserved
        XCTAssertEqual(node?.tr?.p?.v, [540, 960])

        // Scale should be converted from percent (100 → 1.0)
        XCTAssertEqual(node?.tr?.s?.v, [1, 1])

        // Opacity should be converted from percent (100 → 1.0)
        XCTAssertEqual(node?.tr?.o?.v, 1)
    }

    func testCompileLottie_ImageResources() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        XCTAssertNotNil(sceneIR.resources?.images)
        XCTAssertNotNil(sceneIR.resources?.images?["img_001"])

        let imageResource = sceneIR.resources?.images?["img_001"]
        XCTAssertEqual(imageResource?.w, 500)
        XCTAssertEqual(imageResource?.h, 500)
    }

    func testCompileLottie_Timing() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        let node = sceneIR.nodes.first { $0.ty == .image }

        // in/out should be relative to composition start
        XCTAssertEqual(node?.in, 0)
        XCTAssertEqual(node?.out, 90)
    }

    func testCompileLottie_ShapeLayer() throws {
        let animation = try loadLottie("lottie_shape_layer")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        let shapeNode = sceneIR.nodes.first { $0.ty == .shape }
        XCTAssertNotNil(shapeNode)
        XCTAssertNotNil(shapeNode?.payload)

        if case .shape(let payload) = shapeNode?.payload {
            XCTAssertNotNil(payload.fill)
        } else {
            XCTFail("Expected shape payload")
        }
    }

    func testCompileLottie_RenderOrder() throws {
        let animation = try loadLottie("lottie_with_parent")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        // Null layers should not be in renderOrder
        XCTAssertFalse(sceneIR.renderOrder.contains("l_1"))

        // Image layer should be in renderOrder
        XCTAssertTrue(sceneIR.renderOrder.contains("l_2"))
    }

    // MARK: - B3: Non-empty Path Tests

    /// B3.1: Test that masks have non-empty path after compilation
    func testCompileLottie_Masks_PathIsPresent() throws {
        let animation = try loadLottie("lottie_with_mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find node with masks
        let nodeWithMasks = sceneIR.nodes.first { $0.masks != nil && !$0.masks!.isEmpty }
        XCTAssertNotNil(nodeWithMasks, "Should have at least one node with masks")

        guard let masks = nodeWithMasks?.masks else {
            XCTFail("Masks should not be nil")
            return
        }

        // Each mask should have a non-empty path
        for mask in masks {
            // Either v (constant) is present and has vertices, or k (keyframes) is non-empty
            if let pathValue = mask.path.v {
                XCTAssertFalse(pathValue.p.isEmpty, "Mask path vertices should not be empty")
            } else if let keyframes = mask.path.k {
                XCTAssertFalse(keyframes.isEmpty, "Mask path keyframes should not be empty")
            } else {
                XCTFail("Mask path should have either v or k")
            }
        }
    }

    /// B3.2: Test that shape layers have non-empty path after compilation
    func testCompileLottie_ShapeLayer_PathIsPresent() throws {
        let animation = try loadLottie("lottie_shape_layer")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find shape node
        let shapeNode = sceneIR.nodes.first { $0.ty == .shape }
        XCTAssertNotNil(shapeNode, "Should have at least one shape node")

        guard case .shape(let payload) = shapeNode?.payload else {
            XCTFail("Shape node should have shape payload")
            return
        }

        // Path should be present and non-empty
        XCTAssertNotNil(payload.path, "Shape should have a path")

        if let pathValue = payload.path?.v {
            XCTAssertFalse(pathValue.p.isEmpty, "Shape path vertices should not be empty")
            // Rect should have exactly 4 vertices
            XCTAssertEqual(pathValue.p.count, 4, "Rectangle path should have 4 vertices")
        } else if let keyframes = payload.path?.k {
            XCTAssertFalse(keyframes.isEmpty, "Shape path keyframes should not be empty")
        } else {
            XCTFail("Shape path should have either v or k")
        }
    }

    /// PR#18: Test that animated mask paths are now supported
    func testCompileLottie_AnimatedMaskPath_Success() throws {
        let animation = try loadLottie("lottie_animated_mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success for animated mask path, got: \(result)")
            return
        }

        // Find node with masks
        let nodeWithMasks = sceneIR.nodes.first { $0.masks != nil && !$0.masks!.isEmpty }
        XCTAssertNotNil(nodeWithMasks, "Should have at least one node with masks")

        guard let masks = nodeWithMasks?.masks, let mask = masks.first else {
            XCTFail("Masks should not be nil")
            return
        }

        // Animated mask path should have keyframes, not constant value
        XCTAssertNil(mask.path.v, "Animated mask should have no constant value")
        XCTAssertNotNil(mask.path.k, "Animated mask should have keyframes")
        XCTAssertEqual(mask.path.k?.count, 2, "Should have 2 keyframes (from fixture)")

        // PR#18-fixup: Verify frame values (existing fixture has ip=0, so frames should equal t values)
        XCTAssertEqual(mask.path.k?[0].f, 0, "First keyframe should be at frame 0")
        XCTAssertEqual(mask.path.k?[1].f, 30, "Second keyframe should be at frame 30")
    }

    /// PR#18-fixup: Verify frame offset when ip != 0
    func testCompileLottie_AnimatedMaskPath_NonzeroIP_FrameOffset() throws {
        let animation = try loadLottie("lottie_animated_mask_nonzero_ip")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let mask = sceneIR.nodes.first { $0.masks != nil }?.masks?.first
        XCTAssertNotNil(mask?.path.k, "Should have keyframes")

        // ip=10, t=[10,40] → frames should be [0,30]
        XCTAssertEqual(mask?.path.k?[0].f, 0, "Frame should be t(10) - ip(10) = 0")
        XCTAssertEqual(mask?.path.k?[1].f, 30, "Frame should be t(40) - ip(10) = 30")
    }

    /// PR#18-fixup: Missing shape data should return ANIMATION_INVALID
    func testCompileLottie_AnimatedMaskPath_MissingShape_ReturnsAnimationInvalid() throws {
        let animation = try loadLottie("lottie_animated_mask_missing_shape")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure for missing shape data")
            return
        }

        XCTAssertEqual(error.category, "ANIMATION_INVALID")
        XCTAssertTrue(error.message.contains("missing shape data"))
    }

    // MARK: - PR#19: Frame Clamp + Dedup Tests

    /// PR#19: Test that keyframe t > op is clamped to frameCount
    func testCompileLottie_AnimatedMaskPath_FrameClampedAboveFrameCount() throws {
        let animation = try loadLottie("lottie_animated_mask_t_after_op")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let mask = sceneIR.nodes.first { $0.masks != nil }?.masks?.first
        XCTAssertNotNil(mask?.path.k, "Should have keyframes")
        XCTAssertEqual(mask?.path.k?.count, 2, "Should have 2 keyframes")

        // ip=0, op=60 → frameCount=60
        // t=0 → f=0, t=100 → f=60 (clamped)
        XCTAssertEqual(mask?.path.k?[0].f, 0, "First keyframe should be at frame 0")
        XCTAssertEqual(mask?.path.k?[1].f, 60, "Second keyframe should be clamped to frameCount=60")
    }

    /// PR#19: Test that keyframes t < ip are clamped to 0 and deduped
    func testCompileLottie_AnimatedMaskPath_FrameClampedBelowZero() throws {
        let animation = try loadLottie("lottie_animated_mask_t_before_ip")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let mask = sceneIR.nodes.first { $0.masks != nil }?.masks?.first
        XCTAssertNotNil(mask?.path.k, "Should have keyframes")

        // ip=10, op=70 → frameCount=60
        // t=5 → raw=-5 → f=0, t=10 → raw=0 → f=0
        // Both clamp to 0 → dedup leaves 1 keyframe (last wins)
        XCTAssertEqual(mask?.path.k?.count, 1, "Should have 1 keyframe after dedup")
        XCTAssertEqual(mask?.path.k?[0].f, 0, "Keyframe should be at frame 0")
    }

    /// PR#19: Test that duplicate frames after clamp keep the last keyframe
    func testCompileLottie_AnimatedMaskPath_DedupKeepsLastKeyframe() throws {
        let animation = try loadLottie("lottie_animated_mask_duplicate_after_clamp")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let mask = sceneIR.nodes.first { $0.masks != nil }?.masks?.first
        XCTAssertNotNil(mask?.path.k, "Should have keyframes")

        // ip=0, op=60 → frameCount=60
        // t=100 → f=60, t=120 → f=60
        // Both clamp to 60 → dedup leaves 1 keyframe (last wins)
        XCTAssertEqual(mask?.path.k?.count, 1, "Should have 1 keyframe after dedup")
        XCTAssertEqual(mask?.path.k?[0].f, 60, "Keyframe should be at frame 60")

        // Verify it's the second keyframe's shape (v[0] = [50,50])
        XCTAssertEqual(mask?.path.k?[0].v.p[0], [50, 50], "Should have second keyframe's shape (last wins)")
    }

    /// PR#19: Test that hold keyframes preserve h=true
    func testCompileLottie_AnimatedMaskPath_HoldKeyframePreserved() throws {
        let animation = try loadLottie("lottie_animated_mask_hold_keyframe")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let mask = sceneIR.nodes.first { $0.masks != nil }?.masks?.first
        XCTAssertNotNil(mask?.path.k, "Should have keyframes")
        XCTAssertEqual(mask?.path.k?.count, 2, "Should have 2 keyframes")

        // First keyframe has h=1 → should become h=true
        XCTAssertEqual(mask?.path.k?[0].h, true, "First keyframe should have h=true (hold)")
        // Second keyframe has no h → should be nil
        XCTAssertNil(mask?.path.k?[1].h, "Second keyframe should have h=nil")
    }

    // MARK: - C2: RenderOrder Exact Array Test

    /// C2: Test that renderOrder is exactly as specified per spec
    /// Lottie layers[0] (top) should be last in renderOrder (front)
    /// Lottie layers[1] (bottom) should be first in renderOrder (back)
    func testCompileLottie_RenderOrder_IsSpecOrder() throws {
        let animation = try loadLottie("lottie_two_images_order")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Lottie has layers in order: ind=1 (top), ind=2 (bottom)
        // SceneIR renderOrder should be: ["l_2", "l_1"]
        // l_2 is rendered first (back), l_1 is rendered last (front/top)
        XCTAssertEqual(sceneIR.renderOrder, ["l_2", "l_1"], "renderOrder must be exact array, not just contains")
    }

    // MARK: - D2: Start Time Test

    /// D2: Test that st → node.start uses correct formula
    func testCompileLottie_StartTime_UsesLayerStRelativeToCompIp() throws {
        let animation = try loadLottie("lottie_with_start_time")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let node = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(node, "Should find node l_1")

        // st=10, ip(comp)=0 → start = st - ip = 10 - 0 = 10
        XCTAssertEqual(node?.start, 10, "start should be layer.st - comp.ip")
    }

    // MARK: - PR#10-fix: Start = nil when st absent

    /// PR#10-fix blocker 4: When layer.st is absent, node.start should be nil (not 0)
    func testCompileLottie_StartTime_NilWhenStAbsent() throws {
        let animation = try loadLottie("lottie_valid_image")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let node = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(node, "Should find node l_1")

        // No st in fixture → start should be nil
        XCTAssertNil(node?.start, "start should be nil when layer.st is absent")
    }

    // MARK: - PR#10-fix: TrackMatte Adjacency Tests

    /// PR#10-fix blocker 3: Matte layer must be in renderOrder and immediately precede base node
    func testCompileLottie_TrackMatte_MatteAdjacency() throws {
        let animation = try loadLottie("lottie_with_track_matte")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find base node with matte
        let baseNode = sceneIR.nodes.first { $0.id == "l_2" }
        XCTAssertNotNil(baseNode, "Should find base node l_2")
        XCTAssertNotNil(baseNode?.matte, "Base node should have matte")
        XCTAssertEqual(baseNode?.matte?.ref, "l_1", "Matte ref should point to l_1")

        // Matte layer (null) must be in renderOrder
        XCTAssertTrue(sceneIR.renderOrder.contains("l_1"), "Matte layer must be in renderOrder even if null")

        // Adjacency: matte must immediately precede base in renderOrder
        if let matteIndex = sceneIR.renderOrder.firstIndex(of: "l_1"),
           let baseIndex = sceneIR.renderOrder.firstIndex(of: "l_2") {
            XCTAssertEqual(matteIndex + 1, baseIndex, "Matte must immediately precede base in renderOrder")
        } else {
            XCTFail("Both matte and base should be in renderOrder")
        }
    }

    // MARK: - PR#10-fix: Animated Shape Path Error Test

    /// PR#10-fix blocker 5: Animated shape path should return LOTTIE_UNSUPPORTED error
    func testCompileLottie_AnimatedShapePath_ReturnsLottieUnsupported() throws {
        let animation = try loadLottie("lottie_animated_shape")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure for animated shape path")
            return
        }

        XCTAssertEqual(error.category, "LOTTIE_UNSUPPORTED")
        XCTAssertTrue(error.message.contains("animated shape path"))
    }

    // MARK: - PR#10-fix: Missing Asset Dimensions Test

    /// PR#10-fix blocker 2b: Image asset without w/h should return RESOURCE_INVALID
    func testValidateLottie_MissingAssetDimensions_ReturnsResourceInvalid() throws {
        let animation = try loadLottie("lottie_missing_asset_dims")
        let result = LottieValidator.validate(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure for missing asset dimensions")
            return
        }

        XCTAssertEqual(error.category, "RESOURCE_INVALID")
        XCTAssertTrue(error.message.contains("dimensions") || error.message.contains("invalid"))
    }

    // MARK: - PR#11: Vec3 → Vec2 Normalization Tests

    /// T1: Position vec3 [10,20,30] should normalize to vec2 [10,20]
    func testCompileLottie_Vec3Position_NormalizesToVec2() throws {
        let animation = try loadLottie("lottie_vec3_position")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let node = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(node, "Should find node l_1")

        guard let position = node?.tr?.p?.v else {
            XCTFail("Position should exist")
            return
        }

        XCTAssertEqual(position.count, 2, "Position should be vec2")
        XCTAssertEqual(position[0], 10, accuracy: 0.001, "X should be 10")
        XCTAssertEqual(position[1], 20, accuracy: 0.001, "Y should be 20 (Z dropped)")
    }

    /// T2: Scale vec3 [120,120,120] should normalize to vec2 [1.2,1.2] (with percent conversion)
    func testCompileLottie_Vec3Scale_NormalizesToVec2WithPercentConversion() throws {
        let animation = try loadLottie("lottie_vec3_scale")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let node = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(node, "Should find node l_1")

        guard let scale = node?.tr?.s?.v else {
            XCTFail("Scale should exist")
            return
        }

        XCTAssertEqual(scale.count, 2, "Scale should be vec2")
        XCTAssertEqual(scale[0], 1.2, accuracy: 0.001, "Scale X should be 1.2 (120/100)")
        XCTAssertEqual(scale[1], 1.2, accuracy: 0.001, "Scale Y should be 1.2 (Z dropped, 120/100)")
    }

    /// T3: Animated position keyframe vec3 [1,2,3] should normalize to vec2 [1,2]
    func testCompileLottie_Vec3Keyframe_NormalizesToVec2() throws {
        let animation = try loadLottie("lottie_vec3_keyframe")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let node = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(node, "Should find node l_1")

        guard let keyframes = node?.tr?.p?.k else {
            XCTFail("Position keyframes should exist")
            return
        }

        XCTAssertGreaterThanOrEqual(keyframes.count, 1, "Should have at least one keyframe")

        let firstKeyframe = keyframes[0]
        XCTAssertEqual(firstKeyframe.v.count, 2, "Keyframe value should be vec2")
        XCTAssertEqual(firstKeyframe.v[0], 1, accuracy: 0.001, "Keyframe X should be 1")
        XCTAssertEqual(firstKeyframe.v[1], 2, accuracy: 0.001, "Keyframe Y should be 2 (Z dropped)")
    }

    // MARK: - PR#15: Layer Out Clamp Tests

    /// PR#15: Layer out exceeding comp.op should be clamped to frameCount
    func testCompileLottie_LayerOutExceedsComp_ClampedToFrameCount() throws {
        let animation = try loadLottie("lottie_layer_out_exceeds_comp")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let node = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(node, "Should find node l_1")

        // comp: ip=0, op=10 → frameCount=10
        // layer: ip=0, op=12 → rawOut=12, clampedOut=min(max(12,0),10)=10
        XCTAssertEqual(node?.out, 10, "Layer out should be clamped to frameCount (10)")
        XCTAssertEqual(node?.in, 0, "Layer in should remain 0")
    }

    /// PR#15: Layer out clamping resulting in non-positive duration should return ANIMATION_INVALID
    func testCompileLottie_LayerOutClampToError_ReturnsAnimationInvalid() throws {
        let animation = try loadLottie("lottie_layer_out_clamps_to_error")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .failure(let error) = result else {
            XCTFail("Expected failure for layer with non-positive duration after clamp")
            return
        }

        XCTAssertEqual(error.category, "ANIMATION_INVALID")
        XCTAssertTrue(error.message.contains("non-positive duration"))
    }

    // MARK: - PR#28: Rectangle/Ellipse Shape Path Tests

    /// PR#28: Rectangle shape should have 4 vertices at correct positions
    func testCompileLottie_RectangleShape_PathHasCorrectVertices() throws {
        let animation = try loadLottie("lottie_shape_layer")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let shapeNode = sceneIR.nodes.first { $0.ty == .shape }
        XCTAssertNotNil(shapeNode, "Should have shape node")

        guard case .shape(let payload) = shapeNode?.payload,
              let pathValue = payload.path?.v else {
            XCTFail("Shape should have path with constant value")
            return
        }

        // Rectangle should have 4 vertices
        XCTAssertEqual(pathValue.p.count, 4, "Rectangle should have 4 vertices")
        XCTAssertTrue(pathValue.c, "Rectangle path should be closed")

        // Verify it's a 200x200 rect centered at [0,0]
        // Vertices: [-100,-100], [100,-100], [100,100], [-100,100]
        let expectedVertices: [[Float]] = [
            [-100, -100],
            [100, -100],
            [100, 100],
            [-100, 100]
        ]
        for (i, expected) in expectedVertices.enumerated() {
            XCTAssertEqual(pathValue.p[i][0], expected[0], accuracy: 0.001, "Vertex \(i) X should be \(expected[0])")
            XCTAssertEqual(pathValue.p[i][1], expected[1], accuracy: 0.001, "Vertex \(i) Y should be \(expected[1])")
        }

        // Rectangle tangents should be zero (straight lines)
        for i in 0..<4 {
            XCTAssertEqual(pathValue.i[i], [0, 0], "In tangent \(i) should be zero")
            XCTAssertEqual(pathValue.o[i], [0, 0], "Out tangent \(i) should be zero")
        }
    }

    /// PR#28: Ellipse shape should have 4 vertices with bezier tangents
    func testCompileLottie_EllipseShape_PathHasCorrectVertices() throws {
        let animation = try loadLottie("anim-ellipse")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let shapeNode = sceneIR.nodes.first { $0.ty == .shape }
        XCTAssertNotNil(shapeNode, "Should have shape node")

        guard case .shape(let payload) = shapeNode?.payload,
              let pathValue = payload.path?.v else {
            XCTFail("Ellipse shape should have path with constant value")
            return
        }

        // Ellipse should have 4 vertices
        XCTAssertEqual(pathValue.p.count, 4, "Ellipse should have 4 vertices")
        XCTAssertTrue(pathValue.c, "Ellipse path should be closed")

        // Ellipse 300x200 centered at [0,0]
        // rx = 150, ry = 100
        // Vertices: [150,0] (right), [0,100] (bottom), [-150,0] (left), [0,-100] (top)
        let expectedVertices: [[Float]] = [
            [150, 0],    // right
            [0, 100],    // bottom
            [-150, 0],   // left
            [0, -100]    // top
        ]
        for (i, expected) in expectedVertices.enumerated() {
            XCTAssertEqual(pathValue.p[i][0], expected[0], accuracy: 0.001, "Vertex \(i) X should be \(expected[0])")
            XCTAssertEqual(pathValue.p[i][1], expected[1], accuracy: 0.001, "Vertex \(i) Y should be \(expected[1])")
        }

        // Ellipse tangents should be non-zero (bezier curves)
        // kappa ≈ 0.5522847498
        let kappa: Float = 0.5522847498
        let hx = 150 * kappa  // ≈ 82.84
        let hy = 100 * kappa  // ≈ 55.23

        // Out tangents: right→down, bottom→left, left→up, top→right
        XCTAssertEqual(pathValue.o[0][1], hy, accuracy: 1.0, "Right out tangent Y should be ~hy")
        XCTAssertEqual(pathValue.o[1][0], -hx, accuracy: 1.0, "Bottom out tangent X should be ~-hx")

        // In tangents: right←top, bottom←right, left←bottom, top←left
        XCTAssertEqual(pathValue.i[0][1], -hy, accuracy: 1.0, "Right in tangent Y should be ~-hy")
        XCTAssertEqual(pathValue.i[1][0], hx, accuracy: 1.0, "Bottom in tangent X should be ~hx")
    }

    /// PR#28: Ellipse fill color should be preserved
    func testCompileLottie_EllipseShape_FillColorPreserved() throws {
        let animation = try loadLottie("anim-ellipse")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        let shapeNode = sceneIR.nodes.first { $0.ty == .shape }
        guard case .shape(let payload) = shapeNode?.payload,
              let fill = payload.fill else {
            XCTFail("Ellipse shape should have fill")
            return
        }

        // Blue fill [0, 0, 1] + alpha
        let color = fill.color.v ?? []
        XCTAssertEqual(color.count, 4, "Color should have 4 components (RGBA)")
        XCTAssertEqual(color[0], 0, accuracy: 0.001, "Red should be 0")
        XCTAssertEqual(color[1], 0, accuracy: 0.001, "Green should be 0")
        XCTAssertEqual(color[2], 1, accuracy: 0.001, "Blue should be 1")
    }

    // MARK: - PR#28: Determinism Test

    /// PR#28: Compiling the same Lottie twice should produce identical SceneIR
    func testCompileLottie_Determinism_SameInputSameOutput() throws {
        let animation = try loadLottie("lottie_shape_layer")

        let result1 = LottieToSceneIRCompiler.compile(animation)
        let result2 = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR1) = result1,
              case .success(let sceneIR2) = result2 else {
            XCTFail("Both compilations should succeed")
            return
        }

        // Encode both to JSON and compare
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json1 = try encoder.encode(sceneIR1)
        let json2 = try encoder.encode(sceneIR2)

        XCTAssertEqual(json1, json2, "Two compilations of the same input should produce identical JSON")
    }

    // MARK: - PR#29: Mask Structure Tests

    /// PR#29: Mask clip fixture should compile with mask in node.masks
    func testCompileLottie_MaskClip_HasMaskStructure() throws {
        let animation = try loadLottie("anim-mask-clip")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find the masked shape node
        let maskedNode = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(maskedNode, "Should find masked node l_1")

        // Verify masks array exists and has one mask
        guard let masks = maskedNode?.masks else {
            XCTFail("Node should have masks array")
            return
        }

        XCTAssertEqual(masks.count, 1, "Should have exactly 1 mask")

        // Verify mask properties
        let mask = masks[0]
        XCTAssertEqual(mask.op, .add, "Mask operation should be 'add'")
        XCTAssertEqual(mask.isInverted, false, "Mask should not be inverted")

        // Verify mask path has vertices
        guard let pathValue = mask.path.v else {
            XCTFail("Mask should have path value")
            return
        }

        XCTAssertEqual(pathValue.p.count, 4, "Mask path should have 4 vertices (rectangle)")
        XCTAssertEqual(pathValue.c, true, "Mask path should be closed")
    }

    /// PR#29: Track matte alpha fixture should compile with matte reference
    func testCompileLottie_TrackMatteAlpha_HasMatteStructure() throws {
        let animation = try loadLottie("anim-trackmatte-alpha")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find content node (has tt=1)
        let contentNode = sceneIR.nodes.first { $0.id == "l_2" }
        XCTAssertNotNil(contentNode, "Should find content node l_2")

        // Verify matte reference
        guard let matte = contentNode?.matte else {
            XCTFail("Content node should have matte reference")
            return
        }

        XCTAssertEqual(matte.mode, .alpha, "Matte mode should be 'alpha' (tt=1)")
        XCTAssertEqual(matte.ref, "l_1", "Matte should reference matte layer l_1")

        // Verify matte adjacency in renderOrder
        XCTAssertTrue(sceneIR.renderOrder.contains("l_1"), "Matte layer should be in renderOrder")
        XCTAssertTrue(sceneIR.renderOrder.contains("l_2"), "Content layer should be in renderOrder")

        if let matteIndex = sceneIR.renderOrder.firstIndex(of: "l_1"),
           let contentIndex = sceneIR.renderOrder.firstIndex(of: "l_2") {
            XCTAssertEqual(matteIndex + 1, contentIndex, "Matte must immediately precede content in renderOrder")
        } else {
            XCTFail("Both matte and content should be in renderOrder")
        }
    }

    /// PR#29: Matte layer (shape) should have path in payload
    func testCompileLottie_TrackMatteAlpha_MatteLayerHasShapePath() throws {
        let animation = try loadLottie("anim-trackmatte-alpha")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find matte layer node (l_1 is the shape layer)
        let matteNode = sceneIR.nodes.first { $0.id == "l_1" }
        XCTAssertNotNil(matteNode, "Should find matte node l_1")

        // Matte node should be shape type with path directly in payload
        guard let matteNode = matteNode,
              case .shape(let payload) = matteNode.payload else {
            XCTFail("Matte node should have shape payload")
            return
        }

        // Verify path exists (ellipse converted to bezier)
        XCTAssertNotNil(payload.path, "Shape should have path (ellipse converted to bezier)")

        if let pathValue = payload.path?.v {
            XCTAssertEqual(pathValue.p.count, 4, "Ellipse should have 4 vertices")
            XCTAssertEqual(pathValue.c, true, "Ellipse path should be closed")
        }

        // Verify fill exists
        XCTAssertNotNil(payload.fill, "Shape should have fill")
    }

    /// PR#29: Determinism test for mask fixture
    func testCompileLottie_MaskClip_Determinism() throws {
        let animation = try loadLottie("anim-mask-clip")

        let result1 = LottieToSceneIRCompiler.compile(animation)
        let result2 = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR1) = result1,
              case .success(let sceneIR2) = result2 else {
            XCTFail("Both compilations should succeed")
            return
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json1 = try encoder.encode(sceneIR1)
        let json2 = try encoder.encode(sceneIR2)

        XCTAssertEqual(json1, json2, "Mask fixture: same input should produce identical JSON")
    }

    // MARK: - PR#31: Precomp Structure Tests

    /// PR#31: Precomp with mask fixture should compile with nested SceneIR in resources
    func testCompileLottie_PrecompMask_HasPrecompResource() throws {
        let animation = try loadLottie("anim-precomp-mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Root SceneIR should have precomp in resources
        XCTAssertNotNil(sceneIR.resources?.precomps, "SceneIR should have precomps in resources")

        // Precomp resource should exist with key "comp_0"
        guard let precompResource = sceneIR.resources?.precomps?["comp_0"] else {
            XCTFail("Precomp resource 'comp_0' should exist")
            return
        }

        // Nested SceneIR should have canvas
        XCTAssertEqual(precompResource.sceneIR.canvas.width, 540)
        XCTAssertEqual(precompResource.sceneIR.canvas.height, 960)
    }

    /// PR#31: Nested SceneIR should contain node with masks
    func testCompileLottie_PrecompMask_NestedHasMasks() throws {
        let animation = try loadLottie("anim-precomp-mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        guard let precompResource = sceneIR.resources?.precomps?["comp_0"] else {
            XCTFail("Precomp resource 'comp_0' should exist")
            return
        }

        let nestedSceneIR = precompResource.sceneIR

        // Find node with masks inside nested SceneIR
        let maskedNode = nestedSceneIR.nodes.first { $0.masks != nil && !($0.masks?.isEmpty ?? true) }
        XCTAssertNotNil(maskedNode, "Nested SceneIR should contain node with masks")

        // Verify mask properties
        guard let masks = maskedNode?.masks else {
            XCTFail("Masked node should have masks array")
            return
        }

        XCTAssertEqual(masks.count, 1, "Should have exactly 1 mask")
        XCTAssertEqual(masks[0].op, .add, "Mask operation should be 'add'")
    }

    /// PR#31: Nested SceneIR renderOrder should not be empty
    func testCompileLottie_PrecompMask_NestedRenderOrderNotEmpty() throws {
        let animation = try loadLottie("anim-precomp-mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        guard let precompResource = sceneIR.resources?.precomps?["comp_0"] else {
            XCTFail("Precomp resource 'comp_0' should exist")
            return
        }

        let nestedSceneIR = precompResource.sceneIR

        // renderOrder should not be empty
        XCTAssertFalse(nestedSceneIR.renderOrder.isEmpty, "Nested SceneIR renderOrder should not be empty")

        // renderOrder should contain the masked shape node
        XCTAssertTrue(nestedSceneIR.renderOrder.contains("l_1"), "Nested renderOrder should contain l_1")
    }

    /// PR#31: Root SceneIR should have precomp node referencing comp_0
    func testCompileLottie_PrecompMask_RootHasPrecompNode() throws {
        let animation = try loadLottie("anim-precomp-mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find precomp node in root SceneIR
        let precompNode = sceneIR.nodes.first { $0.ty == .precomp }
        XCTAssertNotNil(precompNode, "Root SceneIR should have precomp node")

        // Verify precomp payload references comp_0
        guard let payload = precompNode?.payload,
              case .precomp(let pcPayload) = payload else {
            XCTFail("Precomp node should have precomp payload")
            return
        }

        XCTAssertEqual(pcPayload.ref, "comp_0", "Precomp should reference comp_0")
    }

    // MARK: - PR#31-fixup: Keyframe Sampling Tests

    /// PR#31-fixup B: Test that TrackVec2 with keyframes (no .v) can be created
    /// This validates the data structure that sampleVec2 helper samples from
    func testSceneIR_TrackVec2_KeyframesWithoutConstant() throws {
        // Create a TrackVec2 with keyframes but no constant value
        let keyframe1 = KeyframeVec2(f: 0, v: [100, 200])
        let keyframe2 = KeyframeVec2(f: 30, v: [300, 400])
        let track = TrackVec2(t: "vec2", v: nil, k: [keyframe1, keyframe2])

        // Verify structure
        XCTAssertNil(track.v, "TrackVec2 should have nil constant value")
        XCTAssertNotNil(track.k, "TrackVec2 should have keyframes")
        XCTAssertEqual(track.k?.count, 2, "Should have 2 keyframes")
        XCTAssertEqual(track.k?.first?.v, [100, 200], "First keyframe value should be [100, 200]")

        // Sampling logic: track.v ?? track.k?.first?.v ?? default
        // Since v=nil, we should get first keyframe value
        let sampled = track.v ?? track.k?.first?.v ?? [0, 0]
        XCTAssertEqual(sampled, [100, 200], "Sampled value should be first keyframe value")
    }

    /// PR#31-fixup B: Test that TrackFloat with keyframes (no .v) can be created
    func testSceneIR_TrackFloat_KeyframesWithoutConstant() throws {
        // Create a TrackFloat with keyframes but no constant value
        let keyframe1 = KeyframeFloat(f: 0, v: 45.0)
        let keyframe2 = KeyframeFloat(f: 30, v: 90.0)
        let track = TrackFloat(t: "float", v: nil, k: [keyframe1, keyframe2])

        // Verify structure
        XCTAssertNil(track.v, "TrackFloat should have nil constant value")
        XCTAssertNotNil(track.k, "TrackFloat should have keyframes")
        XCTAssertEqual(track.k?.count, 2, "Should have 2 keyframes")
        XCTAssertEqual(track.k?.first?.v, 45.0, "First keyframe value should be 45.0")

        // Sampling logic: track.v ?? track.k?.first?.v ?? default
        // Since v=nil, we should get first keyframe value
        let sampled = track.v ?? track.k?.first?.v ?? 0
        XCTAssertEqual(sampled, 45.0, "Sampled value should be first keyframe value")
    }

    /// PR#31-fixup B: Test that TrackVec2 with constant value ignores keyframes
    func testSceneIR_TrackVec2_ConstantIgnoresKeyframes() throws {
        // Create a TrackVec2 with both constant and keyframes
        let keyframe1 = KeyframeVec2(f: 0, v: [100, 200])
        let track = TrackVec2(t: "vec2", v: [50, 60], k: [keyframe1])

        // Sampling logic: track.v ?? track.k?.first?.v ?? default
        // Since v is present, it should be used
        let sampled = track.v ?? track.k?.first?.v ?? [0, 0]
        XCTAssertEqual(sampled, [50, 60], "Sampled value should be constant value, not keyframe")
    }

    /// PR#31-fixup A: Test that anchor is present in node transform
    /// This validates the data structure that localRectForNodeContent uses
    func testSceneIR_NodeAnchor_PresentInTransform() throws {
        let animation = try loadLottie("anim-precomp-mask")
        let result = LottieToSceneIRCompiler.compile(animation)

        guard case .success(let sceneIR) = result else {
            XCTFail("Expected success, got: \(result)")
            return
        }

        // Find precomp node
        let precompNode = sceneIR.nodes.first { $0.ty == .precomp }
        XCTAssertNotNil(precompNode, "Should have precomp node")

        // Verify anchor is set in transform
        guard let anchor = precompNode?.tr?.a?.v else {
            XCTFail("Precomp node should have anchor in transform")
            return
        }

        // Anchor should be [270, 480] (center of 540x960 canvas)
        XCTAssertEqual(anchor.count, 2, "Anchor should be vec2")
        XCTAssertEqual(anchor[0], 270, accuracy: 0.001, "Anchor X should be 270")
        XCTAssertEqual(anchor[1], 480, accuracy: 0.001, "Anchor Y should be 480")

        // PR#31-fixup A: Content draws at (0,0) in local space after T(-a) in computeLocalTransform
        // The double-apply bug was: localRect at (-ax,-ay) AND T(-a) in transform = 2x offset
        // Fix: localRect at (0,0), T(-a) handled once in transform
    }
}
