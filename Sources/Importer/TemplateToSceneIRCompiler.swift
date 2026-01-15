import Foundation
import CoreTypes
import TemplateSpec
import SceneIR

/// Compiler that transforms Template Scene into SceneIR skeleton.
/// PR#3: Creates minimal valid SceneIR without Lottie or resources.
public enum TemplateToSceneIRCompiler {

    /// Compiles a Template scene into SceneIR skeleton.
    /// - Parameters:
    ///   - template: Validated Template.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    /// - Returns: Valid SceneIR skeleton.
    /// - Throws: ImportError on failure.
    public static func compile(
        template: Template,
        sceneId: String? = nil
    ) throws -> SceneIR {
        // 1. Select scene
        let scene = try selectScene(from: template, sceneId: sceneId)

        // 2. Build animation bindings map from selected config
        let animBindings = try buildAnimationBindings(for: scene)

        // 3. Build canvas
        let canvas = SceneIRCanvas(
            width: template.canvas.width,
            height: template.canvas.height,
            fps: template.canvas.fps,
            frameCount: scene.durationFrames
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
            out: scene.durationFrames,
            start: nil,
            payload: nil,
            ext: nil
        )
        nodes.append(rootNode)

        // 4.2 MediaBlock container nodes
        for block in scene.mediaBlocks {
            let animId = try getAnimationId(for: block.id, bindings: animBindings, scene: scene)
            let mbNode = buildMediaBlockNode(block: block, animId: animId, frameCount: scene.durationFrames)
            nodes.append(mbNode)
        }

        // 5. Build renderOrder (root first, then mb_* sorted by z asc, then by id)
        let renderOrder = buildRenderOrder(mediaBlocks: scene.mediaBlocks)

        // 6. Assemble SceneIR
        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: canvas,
            nodes: nodes,
            renderOrder: renderOrder,
            resources: nil
        )

        return sceneIR
    }

    // MARK: - Private Helpers

    private static func selectScene(
        from template: Template,
        sceneId: String?
    ) throws -> Scene {
        if let sceneId = sceneId {
            // Find scene by ID
            guard let scene = template.scenes.first(where: { $0.sceneId == sceneId }) else {
                throw ImportError.templateInvalid(
                    message: "scene '\(sceneId)' not found"
                )
            }
            return scene
        } else {
            // Use first scene
            guard let scene = template.scenes.first else {
                throw ImportError.templateInvalid(
                    message: "template must contain at least 1 scene"
                )
            }
            return scene
        }
    }

    /// Builds animation bindings map [blockId: animationId] from selected config.
    private static func buildAnimationBindings(for scene: Scene) throws -> [String: String] {
        // Find selected config
        guard let config = scene.animationConfigurations.first(where: {
            $0.id == scene.selectedAnimationConfiguration
        }) else {
            throw ImportError.bindingInvalid(
                message: "binding: selected animation configuration '\(scene.selectedAnimationConfiguration)' not found in scene '\(scene.sceneId)'"
            )
        }

        // Build blockId -> animationId map
        var bindings: [String: String] = [:]
        for binding in config.blocks {
            bindings[binding.blockId] = binding.animationId
        }
        return bindings
    }

    /// Gets animation ID for a block from bindings map.
    private static func getAnimationId(
        for blockId: String,
        bindings: [String: String],
        scene: Scene
    ) throws -> String {
        guard let animId = bindings[blockId] else {
            throw ImportError.bindingInvalid(
                message: "binding: missing animation binding for block '\(blockId)' in selected config '\(scene.selectedAnimationConfiguration)'"
            )
        }
        return animId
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
        let ext: [String: String] = [
            "slotX": formatFloat(block.slotRect.x),
            "slotY": formatFloat(block.slotRect.y),
            "slotW": formatFloat(block.slotRect.w),
            "slotH": formatFloat(block.slotRect.h),
            "animId": animId
        ]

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

    private static func buildRenderOrder(mediaBlocks: [MediaBlock]) -> [String] {
        // Sort by z ascending, then by id lexicographically
        let sortedBlocks = mediaBlocks.sorted { lhs, rhs in
            if lhs.z != rhs.z {
                return lhs.z < rhs.z
            }
            return lhs.id < rhs.id
        }

        // Root first, then sorted mb_* nodes
        var renderOrder = ["root"]
        for block in sortedBlocks {
            renderOrder.append("mb_\(block.id)")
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
