import XCTest
@testable import Importer
@testable import SceneIR
@testable import CoreTypes

final class SceneIRUserContentBinderTests: XCTestCase {

    // MARK: - Fixture

    /// Creates a minimal SceneIR with one MediaBlock for testing
    /// Based on template_pass structure
    private func makeTestSceneIR() -> SceneIR {
        // img_block-1 node with slotW=400, slotH=300, imgW=1000, imgH=1000
        let imgNode = SceneIRNode(
            id: "img_block-1",
            ty: .image,
            parent: "mb_block-1",
            name: nil,
            tr: NodeTransform(
                p: TrackVec2.constant([0, 0]),
                r: TrackFloat.constant(0),
                s: TrackVec2.constant([0.4, 0.4]),
                a: TrackVec2.constant([500, 500]),
                o: TrackFloat.constant(1)
            ),
            in: 0,
            out: 90,
            start: nil,
            payload: .image(ImagePayload(res: "img_block-1")),
            ext: [
                "slotW": "400",
                "slotH": "300",
                "imgW": "1000",
                "imgH": "1000"
            ]
        )

        // mb_block-1 container node
        let mbNode = SceneIRNode(
            id: "mb_block-1",
            ty: .null,
            parent: "root",
            name: nil,
            tr: NodeTransform(
                p: TrackVec2.constant([300, 350]),
                r: TrackFloat.constant(0),
                s: TrackVec2.constant([1, 1]),
                a: nil,
                o: TrackFloat.constant(1)
            ),
            in: 0,
            out: 90,
            start: nil,
            payload: nil,
            ext: [
                "slotX": "100",
                "slotY": "200",
                "slotW": "400",
                "slotH": "300",
                "animId": "anim-1"
            ]
        )

        // root node
        let rootNode = SceneIRNode(
            id: "root",
            ty: .group,
            parent: nil,
            name: nil,
            tr: nil,
            in: 0,
            out: 90,
            start: nil,
            payload: nil,
            ext: nil
        )

        // Image resource (placeholder)
        let imgResource = ImageResource(
            w: 1000,
            h: 1000,
            uri: "bundle://placeholder.png",
            cs: "srgb",
            alpha: "straight"
        )

        let resources = SceneIRResources(
            images: ["img_block-1": imgResource],
            precomps: nil
        )

        return SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 90),
            nodes: [rootNode, mbNode, imgNode],
            renderOrder: ["root", "mb_block-1"],
            resources: resources
        )
    }

    // MARK: - Success Tests

    func testApplyImage_Success_UpdatesResourceAndTransform() throws {
        // Given: SceneIR with block-1, user image 1000x500
        let sceneIR = makeTestSceneIR()
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 1000,
            height: 500
        )

        // When: Apply binding
        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: Should succeed
        guard case .success(let updatedSceneIR) = result else {
            XCTFail("Expected success, got \(result)")
            return
        }

        // Verify resource updated
        let imgResource = updatedSceneIR.resources?.images?["img_block-1"]
        XCTAssertNotNil(imgResource)
        XCTAssertEqual(imgResource?.uri, "sandbox://user/u1.png")
        XCTAssertEqual(imgResource?.w, 1000)
        XCTAssertEqual(imgResource?.h, 500)

        // Verify node transform updated
        let imgNode = updatedSceneIR.nodes.first { $0.id == "img_block-1" }
        XCTAssertNotNil(imgNode)

        // anchor = center of user image (1000/2, 500/2) = (500, 250)
        let anchor = imgNode?.tr?.a?.v
        XCTAssertNotNil(anchor)
        XCTAssertEqual(anchor?[0], 500, "Anchor X should be 500")
        XCTAssertEqual(anchor?[1], 250, "Anchor Y should be 250")

        // scale = cover = max(slotW/imgW, slotH/imgH) = max(400/1000, 300/500) = max(0.4, 0.6) = 0.6
        let scale = imgNode?.tr?.s?.v
        XCTAssertNotNil(scale)
        XCTAssertEqual(Double(scale?[0] ?? 0), 0.6, accuracy: 0.0001, "Scale X should be 0.6")
        XCTAssertEqual(Double(scale?[1] ?? 0), 0.6, accuracy: 0.0001, "Scale Y should be 0.6")

        // position = [0, 0]
        let position = imgNode?.tr?.p?.v
        XCTAssertNotNil(position)
        XCTAssertEqual(position?[0], 0, "Position X should be 0")
        XCTAssertEqual(position?[1], 0, "Position Y should be 0")

        // rotation = 0
        let rotation = imgNode?.tr?.r?.v
        XCTAssertEqual(rotation, 0, "Rotation should be 0")

        // ext should have updated imgW/imgH
        XCTAssertEqual(imgNode?.ext?["imgW"], "1000")
        XCTAssertEqual(imgNode?.ext?["imgH"], "500")
    }

    func testApplyImage_DoesNotModifyContainerNode() throws {
        // Given: SceneIR with block-1
        let sceneIR = makeTestSceneIR()
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 1000,
            height: 500
        )

        // Get original mb_block-1 transform
        let originalMbNode = sceneIR.nodes.first { $0.id == "mb_block-1" }
        let originalPosition = originalMbNode?.tr?.p?.v

        // When: Apply binding
        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: mb_block-1 transform should NOT change
        guard case .success(let updatedSceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        let updatedMbNode = updatedSceneIR.nodes.first { $0.id == "mb_block-1" }
        let updatedPosition = updatedMbNode?.tr?.p?.v

        XCTAssertEqual(originalPosition, updatedPosition, "Container node position should not change")
        XCTAssertEqual(updatedPosition?[0], 300, "mb_block-1 position X should remain 300")
        XCTAssertEqual(updatedPosition?[1], 350, "mb_block-1 position Y should remain 350")
    }

    func testApplyImage_OriginalSceneIRUnchanged() throws {
        // Given: SceneIR with block-1
        let sceneIR = makeTestSceneIR()
        let originalURI = sceneIR.resources?.images?["img_block-1"]?.uri
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 1000,
            height: 500
        )

        // When: Apply binding
        _ = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: Original SceneIR should be unchanged (immutable)
        XCTAssertEqual(
            sceneIR.resources?.images?["img_block-1"]?.uri,
            originalURI,
            "Original SceneIR should not be modified"
        )
    }

    // MARK: - Error Tests

    func testApplyImage_MissingResource_ReturnsError() throws {
        // Given: SceneIR with resource removed
        var sceneIR = makeTestSceneIR()
        sceneIR = SceneIR(
            version: sceneIR.version,
            requires: sceneIR.requires,
            canvas: sceneIR.canvas,
            nodes: sceneIR.nodes,
            renderOrder: sceneIR.renderOrder,
            resources: SceneIRResources(images: [:], precomps: nil) // Empty images!
        )

        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 1000,
            height: 500
        )

        // When: Apply binding
        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: Should fail with SCENEIR_INVALID
        guard case .failure(let error) = result else {
            XCTFail("Expected failure, got success")
            return
        }

        XCTAssertEqual(error.category, "BINDING_INVALID")
        XCTAssertTrue(error.message.contains("img_block-1"), "Error should mention resource key")
    }

    func testApplyImage_MissingNode_ReturnsError() throws {
        // Given: SceneIR with node removed
        var sceneIR = makeTestSceneIR()
        let nodesWithoutImg = sceneIR.nodes.filter { $0.id != "img_block-1" }
        sceneIR = SceneIR(
            version: sceneIR.version,
            requires: sceneIR.requires,
            canvas: sceneIR.canvas,
            nodes: nodesWithoutImg, // img_block-1 removed!
            renderOrder: sceneIR.renderOrder,
            resources: sceneIR.resources
        )

        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 1000,
            height: 500
        )

        // When: Apply binding
        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: Should fail with BINDING_INVALID
        guard case .failure(let error) = result else {
            XCTFail("Expected failure, got success")
            return
        }

        XCTAssertEqual(error.category, "BINDING_INVALID")
        XCTAssertTrue(error.message.contains("img_block-1"), "Error should mention node id")
    }

    func testApplyImage_MissingSlotDimensions_ReturnsError() throws {
        // Given: SceneIR with slotW/slotH removed from ext
        var sceneIR = makeTestSceneIR()
        let imgNodeIndex = sceneIR.nodes.firstIndex { $0.id == "img_block-1" }!
        let imgNode = sceneIR.nodes[imgNodeIndex]

        // Remove slotW/slotH from ext
        let brokenNode = SceneIRNode(
            id: imgNode.id,
            ty: imgNode.ty,
            parent: imgNode.parent,
            name: imgNode.name,
            tr: imgNode.tr,
            in: imgNode.in,
            out: imgNode.out,
            start: imgNode.start,
            payload: imgNode.payload,
            ext: [:] // Empty ext!
        )

        var nodes = sceneIR.nodes
        nodes[imgNodeIndex] = brokenNode

        sceneIR = SceneIR(
            version: sceneIR.version,
            requires: sceneIR.requires,
            canvas: sceneIR.canvas,
            nodes: nodes,
            renderOrder: sceneIR.renderOrder,
            resources: sceneIR.resources
        )

        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 1000,
            height: 500
        )

        // When: Apply binding
        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: Should fail with BINDING_INVALID
        guard case .failure(let error) = result else {
            XCTFail("Expected failure, got success")
            return
        }

        XCTAssertEqual(error.category, "BINDING_INVALID")
        XCTAssertTrue(error.message.contains("slotW") || error.message.contains("slotH"), "Error should mention missing slot dimensions")
    }

    func testApplyImage_InvalidUserImageDimensions_ReturnsError() throws {
        // Given: SceneIR with block-1, user image with invalid dimensions
        let sceneIR = makeTestSceneIR()
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/u1.png",
            width: 0,  // Invalid!
            height: 500
        )

        // When: Apply binding
        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        // Then: Should fail with RESOURCE_INVALID
        guard case .failure(let error) = result else {
            XCTFail("Expected failure, got success")
            return
        }

        XCTAssertEqual(error.category, "RESOURCE_INVALID")
        XCTAssertTrue(error.message.contains("dimensions"), "Error should mention invalid dimensions")
    }

    // MARK: - Scale Calculation Tests

    func testApplyImage_CoverScale_WiderImage() throws {
        // Given: slot 400x300, user image 2000x1000 (wider aspect ratio)
        // cover = max(400/2000, 300/1000) = max(0.2, 0.3) = 0.3
        let sceneIR = makeTestSceneIR()
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/wide.png",
            width: 2000,
            height: 1000
        )

        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        guard case .success(let updatedSceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        let imgNode = updatedSceneIR.nodes.first { $0.id == "img_block-1" }
        let scale = imgNode?.tr?.s?.v

        XCTAssertEqual(Double(scale?[0] ?? 0), 0.3, accuracy: 0.0001, "Cover scale for wider image should be 0.3")
        XCTAssertEqual(Double(scale?[1] ?? 0), 0.3, accuracy: 0.0001, "Cover scale should be uniform")
    }

    func testApplyImage_CoverScale_TallerImage() throws {
        // Given: slot 400x300, user image 500x1000 (taller aspect ratio)
        // cover = max(400/500, 300/1000) = max(0.8, 0.3) = 0.8
        let sceneIR = makeTestSceneIR()
        let userImage = SceneIRUserContentBinder.BoundImage(
            uri: "sandbox://user/tall.png",
            width: 500,
            height: 1000
        )

        let result = SceneIRUserContentBinder.applyImage(
            sceneIR: sceneIR,
            blockId: "block-1",
            userImage: userImage
        )

        guard case .success(let updatedSceneIR) = result else {
            XCTFail("Expected success")
            return
        }

        let imgNode = updatedSceneIR.nodes.first { $0.id == "img_block-1" }
        let scale = imgNode?.tr?.s?.v

        XCTAssertEqual(Double(scale?[0] ?? 0), 0.8, accuracy: 0.0001, "Cover scale for taller image should be 0.8")
        XCTAssertEqual(Double(scale?[1] ?? 0), 0.8, accuracy: 0.0001, "Cover scale should be uniform")
    }
}
