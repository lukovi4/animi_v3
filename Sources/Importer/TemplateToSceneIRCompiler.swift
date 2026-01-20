import Foundation
import CoreTypes
import TemplateSpec
import SceneIR

/// Compiler that transforms Template Scene into SceneIR skeleton.
/// PR#3: Creates minimal valid SceneIR without Lottie or resources.
/// PR#7: Adds image nodes and resources.images for each MediaBlock.
/// PR#20: Adds precomp embedding for compiled Lottie animations.
/// PR#20-fixup: Result API + precompKey contract.
/// PR#21: Adds support for real image resources from template bundle.
public enum TemplateToSceneIRCompiler {

    // MARK: - Precomp Key Contract (PR#20-fixup MUST-1)

    /// PR#20-fixup: Single source of truth for precomp resource keys.
    /// Contract:
    /// - precompKey(animationId) = "anim_\(animationId)"
    /// - precompNode.ref = precompKey(animationId)
    /// - resources.precomps[precompNode.ref] MUST exist
    public static func precompKey(for animationId: String) -> String {
        return "anim_\(animationId)"
    }

    // MARK: - Public API

    /// Compiles a Template scene into SceneIR skeleton (without animations).
    /// - Parameters:
    ///   - template: Validated Template.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    /// - Returns: `.success(SceneIR)` or `.failure(ImportError)`.
    public static func compile(
        template: Template,
        sceneId: String? = nil
    ) -> Result<SceneIR, ImportError> {
        return compile(template: template, sceneId: sceneId, compiledAnimations: [:])
    }

    /// PR#20: Compiles a Template scene into SceneIR with embedded animation precomps.
    /// PR#21: Added loadedImages parameter for real image resources.
    /// - Parameters:
    ///   - template: Validated Template.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    ///   - compiledAnimations: Map of animationId to compiled SceneIR (from Lottie).
    ///   - loadedImages: Map of imageId to ImageInfo with dimensions (from load_image stage).
    /// - Returns: `.success(SceneIR)` or `.failure(ImportError)`.
    public static func compile(
        template: Template,
        sceneId: String? = nil,
        compiledAnimations: [String: SceneIR],
        loadedImages: [String: ImageInfo] = [:]
    ) -> Result<SceneIR, ImportError> {
        // 1. Select scene
        let scene: Scene
        switch selectScene(from: template, sceneId: sceneId) {
        case .success(let s): scene = s
        case .failure(let error): return .failure(error)
        }

        // 2. Build animation bindings map from selected config
        let animBindings: [String: String]
        switch buildAnimationBindings(for: scene) {
        case .success(let b): animBindings = b
        case .failure(let error): return .failure(error)
        }

        // 3. Build canvas
        // PR#20-fixup2: durationFrames contract
        // Rule: scene.durationFrames = frameCount (number of frames, out is exclusive)
        // - durationFrames >= 1 (enforced by TemplateValidator)
        // - in = 0, out = durationFrames
        // - Valid frames: 0..<durationFrames (e.g., durationFrames=90 → frames 0...89)
        // - SceneIR validator requires in < out, so durationFrames >= 1 guarantees 0 < durationFrames
        let frameCount = scene.durationFrames

        let canvas = SceneIRCanvas(
            width: template.canvas.width,
            height: template.canvas.height,
            fps: template.canvas.fps,
            frameCount: frameCount
        )

        // 4. Build nodes
        var nodes: [SceneIRNode] = []

        // 4.1 Root node
        let rootNode = SceneIRNode(
            id: "root",
            ty: .group,
            parent: nil,
            name: nil,
            tr: nil,
            in: 0,
            out: frameCount,
            start: nil,
            payload: nil,
            ext: nil
        )
        nodes.append(rootNode)

        // 4.2 MediaBlock container nodes + image nodes + precomp nodes
        var imageResources: [String: ImageResource] = [:]
        for block in scene.mediaBlocks {
            let animId: String
            switch getAnimationId(for: block.id, bindings: animBindings, scene: scene) {
            case .success(let id): animId = id
            case .failure(let error): return .failure(error)
            }

            let mbNode = buildMediaBlockNode(block: block, animId: animId, frameCount: frameCount)
            nodes.append(mbNode)

            // PR#7: Add image node as child of mb_* node
            let imgNode = buildImageNode(block: block, frameCount: frameCount)
            nodes.append(imgNode)

            // PR#20-fixup: Add precomp node if animation exists in compiledAnimations
            if compiledAnimations[animId] != nil {
                let precompNode = buildPrecompNode(block: block, animId: animId, frameCount: frameCount)
                nodes.append(precompNode)
            }

            // PR#7: Add image resource (placeholder)
            let imgResource = buildImageResource(block: block)
            imageResources["img_\(block.id)"] = imgResource
        }

        // PR#21-fixup: Add real image resources from scene.resources.images
        // Contract: if scene declares imageId, loadedImages MUST contain it
        if let sceneImages = scene.resources.images {
            for (imageId, filename) in sceneImages {
                guard let imageInfo = loadedImages[imageId] else {
                    return .failure(.resourceInvalid(
                        message: "Image '\(imageId)' declared in scene '\(scene.sceneId)' but not loaded (filename: '\(filename)')"
                    ))
                }
                let resource = ImageResource(
                    w: imageInfo.width,
                    h: imageInfo.height,
                    uri: "bundle://images/\(filename)",
                    cs: "srgb",
                    alpha: "straight"
                )
                imageResources[imageId] = resource
            }
        }

        // 5. Build renderOrder (only renderable nodes: img_*, pc_*)
        // PR#22-fixup: renderOrder must contain ONLY renderable nodes (not root/mb_*)
        // Order: sorted by block z asc, tie-break by blockId; within block: img before pc
        let renderOrder = buildRenderOrder(mediaBlocks: scene.mediaBlocks, compiledAnimations: compiledAnimations, animBindings: animBindings)

        // 6. Build resources
        // PR#20: Build precomps from compiled animations using precompKey contract
        var precompResources: [String: PrecompResource]?
        if !compiledAnimations.isEmpty {
            precompResources = [:]
            for (animationId, animSceneIR) in compiledAnimations {
                let key = precompKey(for: animationId)
                precompResources?[key] = PrecompResource(sceneIR: animSceneIR)
            }
        }

        let resources = SceneIRResources(
            images: imageResources.isEmpty ? nil : imageResources,
            precomps: precompResources
        )

        // 7. Assemble SceneIR
        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: canvas,
            nodes: nodes,
            renderOrder: renderOrder,
            resources: resources
        )

        return .success(sceneIR)
    }

    // MARK: - Private Helpers

    private static func selectScene(
        from template: Template,
        sceneId: String?
    ) -> Result<Scene, ImportError> {
        if let sceneId = sceneId {
            // Find scene by ID
            guard let scene = template.scenes.first(where: { $0.sceneId == sceneId }) else {
                return .failure(.templateInvalid(
                    message: "scene '\(sceneId)' not found"
                ))
            }
            return .success(scene)
        } else {
            // Use first scene
            guard let scene = template.scenes.first else {
                return .failure(.templateInvalid(
                    message: "template must contain at least 1 scene"
                ))
            }
            return .success(scene)
        }
    }

    /// Builds animation bindings map [blockId: animationId] from selected config.
    private static func buildAnimationBindings(for scene: Scene) -> Result<[String: String], ImportError> {
        // Find selected config
        guard let config = scene.animationConfigurations.first(where: {
            $0.id == scene.selectedAnimationConfiguration
        }) else {
            return .failure(.bindingInvalid(
                message: "binding: selected animation configuration '\(scene.selectedAnimationConfiguration)' not found in scene '\(scene.sceneId)'"
            ))
        }

        // Build blockId -> animationId map
        var bindings: [String: String] = [:]
        for binding in config.blocks {
            bindings[binding.blockId] = binding.animationId
        }
        return .success(bindings)
    }

    /// Gets animation ID for a block from bindings map.
    private static func getAnimationId(
        for blockId: String,
        bindings: [String: String],
        scene: Scene
    ) -> Result<String, ImportError> {
        guard let animId = bindings[blockId] else {
            return .failure(.bindingInvalid(
                message: "binding: missing animation binding for block '\(blockId)' in selected config '\(scene.selectedAnimationConfiguration)'"
            ))
        }
        return .success(animId)
    }

    private static func buildMediaBlockNode(
        block: MediaBlock,
        animId: String,
        frameCount: Int
    ) -> SceneIRNode {
        let nodeId = "mb_\(block.id)"

        // Calculate position from slotRect center
        let px = block.slotRect.x + block.slotRect.w / 2
        let py = block.slotRect.y + block.slotRect.h / 2

        // Build transform
        let transform = NodeTransform(
            p: TrackVec2.constant([px, py]),
            r: TrackFloat.constant(0),
            s: TrackVec2.constant([1, 1]),
            a: nil,
            o: TrackFloat.constant(1)
        )

        // Build ext with slotRect values and animId
        // PR#25: Add slotR only if cornerRadius > 0
        var ext: [String: String] = [
            "slotX": formatFloat(block.slotRect.x),
            "slotY": formatFloat(block.slotRect.y),
            "slotW": formatFloat(block.slotRect.w),
            "slotH": formatFloat(block.slotRect.h),
            "animId": animId
        ]
        if block.effectiveCornerRadius > 0 {
            ext["slotR"] = formatFloat(block.effectiveCornerRadius)
        }

        return SceneIRNode(
            id: nodeId,
            ty: .null,
            parent: "root",
            name: nil,
            tr: transform,
            in: 0,
            out: frameCount,
            start: nil,
            payload: nil,
            ext: ext
        )
    }

    /// PR#9: Builds image node as child of mb_* container with fit-based scale and centered anchor.
    private static func buildImageNode(
        block: MediaBlock,
        frameCount: Int
    ) -> SceneIRNode {
        let nodeId = "img_\(block.id)"
        let parentId = "mb_\(block.id)"
        let resourceId = "img_\(block.id)"

        // PR#8: Calculate scale based on content.fit
        // Placeholder is 1000x1000, slot dimensions from slotRect
        let imgW: Float = 1000
        let imgH: Float = 1000
        let slotW = block.slotRect.w
        let slotH = block.slotRect.h

        let scale: Float
        switch block.content.fit {
        case .contain:
            scale = min(slotW / imgW, slotH / imgH)
        case .cover:
            scale = max(slotW / imgW, slotH / imgH)
        }

        // PR#9: Transform with centered anchor for proper visual centering
        // anchor = center of placeholder image (500, 500)
        // position = [0,0] in parent mb_* space
        let transform = NodeTransform(
            p: TrackVec2.constant([0, 0]),
            r: TrackFloat.constant(0),
            s: TrackVec2.constant([scale, scale]),
            a: TrackVec2.constant([imgW / 2, imgH / 2]),
            o: TrackFloat.constant(1)
        )

        // PR#9: ext with slotW/slotH and imgW/imgH for debugging
        let ext: [String: String] = [
            "slotW": formatFloat(slotW),
            "slotH": formatFloat(slotH),
            "imgW": formatFloat(imgW),
            "imgH": formatFloat(imgH)
        ]

        return SceneIRNode(
            id: nodeId,
            ty: .image,
            parent: parentId,
            name: nil,
            tr: transform,
            in: 0,
            out: frameCount,
            start: nil,
            payload: .image(ImagePayload(res: resourceId)),
            ext: ext
        )
    }

    /// PR#20-fixup: Builds precomp node for embedded animation.
    /// Uses precompKey contract for ref to ensure resources.precomps[ref] exists.
    /// PR#18 spec: precomp nodes MUST have time field (constant 0.0 in v1).
    private static func buildPrecompNode(
        block: MediaBlock,
        animId: String,
        frameCount: Int
    ) -> SceneIRNode {
        let nodeId = "pc_\(block.id)"
        let parentId = "mb_\(block.id)"
        let ref = precompKey(for: animId)

        // Precomp nodes need transform
        let transform = NodeTransform(
            p: TrackVec2.constant([0, 0]),
            r: TrackFloat.constant(0),
            s: TrackVec2.constant([1, 1]),
            a: nil,
            o: TrackFloat.constant(1)
        )

        return SceneIRNode(
            id: nodeId,
            ty: .precomp,
            parent: parentId,
            name: nil,
            tr: transform,
            in: 0,
            out: frameCount,
            start: nil,
            payload: .precomp(PrecompPayload(ref: ref)),
            ext: nil,
            time: TrackFloat.constant(0)  // PR#18: required for precomp nodes
        )
    }

    /// PR#8: Builds image resource for a MediaBlock.
    /// Fixed 1000x1000 placeholder size to make fit scaling visible.
    private static func buildImageResource(block: MediaBlock) -> ImageResource {
        return ImageResource(
            w: 1000,
            h: 1000,
            uri: "bundle://placeholder.png",
            cs: "srgb",
            alpha: "straight"
        )
    }

    /// PR#22-fixup: Builds renderOrder with ONLY renderable nodes.
    /// Contract:
    /// - NO root, NO mb_* (non-renderable containers)
    /// - Only img_* and pc_* (renderable content)
    /// - Order: blocks sorted by z asc, tie-break by blockId
    /// - Within each block: img_<blockId> first, then pc_<blockId> (if exists)
    private static func buildRenderOrder(
        mediaBlocks: [MediaBlock],
        compiledAnimations: [String: SceneIR],
        animBindings: [String: String]
    ) -> [String] {
        // Sort by z ascending, then by id lexicographically
        let sortedBlocks = mediaBlocks.sorted { lhs, rhs in
            if lhs.z != rhs.z {
                return lhs.z < rhs.z
            }
            return lhs.id < rhs.id
        }

        // Build renderOrder: only renderable nodes (img_*, pc_*)
        var renderOrder: [String] = []
        for block in sortedBlocks {
            // 1. img_<blockId> always exists for MediaBlock
            renderOrder.append("img_\(block.id)")

            // 2. pc_<blockId> only if animation was compiled
            if let animId = animBindings[block.id],
               compiledAnimations[animId] != nil {
                renderOrder.append("pc_\(block.id)")
            }
        }

        return renderOrder
    }

    /// Formats Float as stable string: integer if whole, otherwise trimmed decimal.
    /// Uses en_US_POSIX locale to ensure dot decimal separator.
    private static func formatFloat(_ value: Float) -> String {
        // Check if value is a whole number
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(value))
        }
        // Use String(format:) for consistent decimal representation
        // Trim trailing zeros after decimal point
        let formatted = String(format: "%.6f", value)
        var result = formatted
        // Remove trailing zeros
        while result.hasSuffix("0") {
            result.removeLast()
        }
        // Remove trailing decimal point if no decimals left
        if result.hasSuffix(".") {
            result.removeLast()
        }
        return result
    }
}
