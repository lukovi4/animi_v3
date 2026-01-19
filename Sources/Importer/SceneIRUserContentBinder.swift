import Foundation
import SceneIR
import CoreTypes

/// PR#22: Runtime binding of user content (photos) into SceneIR MediaBlocks.
///
/// Architecture:
/// - `mb_<blockId>` = container node (position = slot center, NOT modified by binding)
/// - `img_<blockId>` = content node (transform recalculated for user image)
///
/// Binding modifies only `img_<blockId>`:
/// - resources.images["img_<blockId>"] = user image (uri, w, h)
/// - node transform: anchor = center of user image, scale = cover, p = [0,0], r = 0
public enum SceneIRUserContentBinder {

    // MARK: - Types

    /// User image to bind into a MediaBlock
    public struct BoundImage {
        public let uri: String
        public let width: Int
        public let height: Int

        public init(uri: String, width: Int, height: Int) {
            self.uri = uri
            self.width = width
            self.height = height
        }
    }

    // MARK: - Public API

    /// Applies user image to a MediaBlock in SceneIR.
    ///
    /// - Parameters:
    ///   - sceneIR: Original SceneIR (not modified)
    ///   - blockId: MediaBlock ID (e.g., "block-1")
    ///   - userImage: User image with uri and dimensions
    /// - Returns: New SceneIR with user image bound, or error
    ///
    /// Contract:
    /// - Only modifies `img_<blockId>` node transform and resource
    /// - Does NOT modify `mb_<blockId>` container transform
    /// - Returns error if required structure is missing (no silent fallback)
    public static func applyImage(
        sceneIR: SceneIR,
        blockId: String,
        userImage: BoundImage
    ) -> Result<SceneIR, ImportError> {
        let imgNodeId = "img_\(blockId)"
        let resourceKey = "img_\(blockId)"

        // 1. Validate user image dimensions
        guard userImage.width > 0, userImage.height > 0 else {
            return .failure(.resourceInvalid(
                message: "User image has invalid dimensions (\(userImage.width)x\(userImage.height))"
            ))
        }

        // 2. Find img_<blockId> node
        guard let imgNodeIndex = sceneIR.nodes.firstIndex(where: { $0.id == imgNodeId }) else {
            return .failure(.bindingInvalid(
                message: "Node '\(imgNodeId)' not found in SceneIR (required for user content binding)"
            ))
        }
        let imgNode = sceneIR.nodes[imgNodeIndex]

        // 3. Validate resource exists
        guard sceneIR.resources?.images?[resourceKey] != nil else {
            return .failure(.bindingInvalid(
                message: "Resource '\(resourceKey)' not found in SceneIR.resources.images"
            ))
        }

        // 4. Extract slot dimensions from node ext
        guard let slotWStr = imgNode.ext?["slotW"],
              let slotHStr = imgNode.ext?["slotH"],
              let slotW = Float(slotWStr),
              let slotH = Float(slotHStr),
              slotW > 0, slotH > 0 else {
            return .failure(.bindingInvalid(
                message: "Node '\(imgNodeId)' missing valid slotW/slotH in ext"
            ))
        }

        // 5. Calculate cover+center transform
        let contentW = Float(userImage.width)
        let contentH = Float(userImage.height)

        // cover: scale to fill slot completely
        let scaleFit = max(slotW / contentW, slotH / contentH)

        // anchor at center of user image
        let anchorX = contentW / 2
        let anchorY = contentH / 2

        // 6. Build new transform
        let newTransform = NodeTransform(
            p: TrackVec2.constant([0, 0]),           // position in parent space
            r: TrackFloat.constant(0),               // no rotation
            s: TrackVec2.constant([scaleFit, scaleFit]),  // cover scale
            a: TrackVec2.constant([anchorX, anchorY]),    // center anchor
            o: imgNode.tr?.o ?? TrackFloat.constant(1)    // preserve opacity
        )

        // 7. Build new ext (update imgW/imgH)
        var newExt = imgNode.ext ?? [:]
        newExt["imgW"] = formatFloat(contentW)
        newExt["imgH"] = formatFloat(contentH)

        // 8. Build updated node
        let updatedNode = SceneIRNode(
            id: imgNode.id,
            ty: imgNode.ty,
            parent: imgNode.parent,
            name: imgNode.name,
            tr: newTransform,
            in: imgNode.in,
            out: imgNode.out,
            start: imgNode.start,
            payload: imgNode.payload,
            ext: newExt
        )

        // 9. Build updated nodes array
        var updatedNodes = sceneIR.nodes
        updatedNodes[imgNodeIndex] = updatedNode

        // 10. Build updated image resource
        let updatedImageResource = ImageResource(
            w: userImage.width,
            h: userImage.height,
            uri: userImage.uri,
            cs: "srgb",
            alpha: "straight"
        )

        // 11. Build updated resources
        var updatedImages = sceneIR.resources?.images ?? [:]
        updatedImages[resourceKey] = updatedImageResource

        let updatedResources = SceneIRResources(
            images: updatedImages,
            precomps: sceneIR.resources?.precomps
        )

        // 12. Build new SceneIR (immutable)
        let updatedSceneIR = SceneIR(
            version: sceneIR.version,
            requires: sceneIR.requires,
            canvas: sceneIR.canvas,
            nodes: updatedNodes,
            renderOrder: sceneIR.renderOrder,
            resources: updatedResources
        )

        return .success(updatedSceneIR)
    }

    // MARK: - Private Helpers

    /// Formats Float as stable string: integer if whole, otherwise trimmed decimal.
    private static func formatFloat(_ value: Float) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(value))
        }
        let formatted = String(format: "%.6f", value)
        var result = formatted
        while result.hasSuffix("0") {
            result.removeLast()
        }
        if result.hasSuffix(".") {
            result.removeLast()
        }
        return result
    }
}
