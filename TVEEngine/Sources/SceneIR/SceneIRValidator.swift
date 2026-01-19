import Foundation
import CoreTypes

/// Validator for SceneIR structure.
/// Based on SceneIR Specification v1.0.
public enum SceneIRValidator {

    // MARK: - v1 Fixed Profile Constants

    public static let requiredVersion = 1
    public static let requiredCapability = "core.v1"
    public static let requiredWidth = 1080
    public static let requiredHeight = 1920
    public static let requiredFPS = 30

    // MARK: - Public API

    /// Validates a SceneIR and returns Result.
    /// - Parameter sceneIR: The SceneIR to validate.
    /// - Returns: `.success(())` if valid, `.failure(ImportError)` otherwise.
    public static func validate(_ sceneIR: SceneIR) -> Result<Void, ImportError> {
        // 1. Validate version
        if let error = validateVersion(sceneIR.version) {
            return .failure(error)
        }

        // 2. Validate requires contains "core.v1"
        if let error = validateRequires(sceneIR.requires) {
            return .failure(error)
        }

        // 3. Validate canvas (fixed profile)
        if let error = validateCanvas(sceneIR.canvas) {
            return .failure(error)
        }

        // 4. Validate frameCount > 0
        if let error = validateFrameCount(sceneIR.canvas.frameCount) {
            return .failure(error)
        }

        // 5. Validate nodes
        if let error = validateNodes(sceneIR.nodes, frameCount: sceneIR.canvas.frameCount, resources: sceneIR.resources) {
            return .failure(error)
        }

        // 6. Validate renderOrder
        if let error = validateRenderOrder(sceneIR.renderOrder, nodes: sceneIR.nodes) {
            return .failure(error)
        }

        return .success(())
    }

    // MARK: - Version Validation

    private static func validateVersion(_ version: Int) -> ImportError? {
        guard version == requiredVersion else {
            return .templateInvalid(
                message: "sceneir: version must be \(requiredVersion), got \(version)"
            )
        }
        return nil
    }

    // MARK: - Requires Validation

    private static func validateRequires(_ requires: [String]) -> ImportError? {
        guard requires.contains(requiredCapability) else {
            return .templateInvalid(
                message: "sceneir: requires must contain '\(requiredCapability)'"
            )
        }
        return nil
    }

    // MARK: - Canvas Validation

    private static func validateCanvas(_ canvas: SceneIRCanvas) -> ImportError? {
        guard canvas.width == requiredWidth,
              canvas.height == requiredHeight,
              canvas.fps == requiredFPS else {
            return .templateProfileUnsupported(
                message: "sceneir: canvas must be \(requiredWidth)×\(requiredHeight) @ \(requiredFPS)fps, got \(canvas.width)×\(canvas.height) @ \(canvas.fps)fps"
            )
        }
        return nil
    }

    private static func validateFrameCount(_ frameCount: Int) -> ImportError? {
        guard frameCount > 0 else {
            return .templateInvalid(
                message: "sceneir: canvas.frameCount must be > 0, got \(frameCount)"
            )
        }
        return nil
    }

    // MARK: - Nodes Validation

    private static func validateNodes(_ nodes: [SceneIRNode], frameCount: Int, resources: SceneIRResources?) -> ImportError? {
        // Check node id uniqueness
        var seenIds = Set<String>()
        for node in nodes {
            if seenIds.contains(node.id) {
                return .templateInvalid(
                    message: "sceneir: duplicate node id '\(node.id)'"
                )
            }
            seenIds.insert(node.id)
        }

        // Validate each node
        for node in nodes {
            if let error = validateNode(node, allNodeIds: seenIds, frameCount: frameCount, resources: resources) {
                return error
            }
        }

        return nil
    }

    private static func validateNode(_ node: SceneIRNode, allNodeIds: Set<String>, frameCount: Int, resources: SceneIRResources?) -> ImportError? {
        // Validate parent exists (if specified)
        if let parent = node.parent {
            guard allNodeIds.contains(parent) else {
                return .templateInvalid(
                    message: "sceneir: node '\(node.id)' references non-existent parent '\(parent)'"
                )
            }
        }

        // Validate in/out range (if specified)
        // PR#18: in must be strictly less than out (no zero-duration nodes)
        if let inFrame = node.in, let outFrame = node.out {
            // in < out (strictly)
            guard inFrame < outFrame else {
                return .templateInvalid(
                    message: "sceneir: node '\(node.id)' has in (\(inFrame)) >= out (\(outFrame))"
                )
            }
        }

        // Validate in is within frameCount (if specified)
        if let inFrame = node.in {
            guard inFrame >= 0 && inFrame <= frameCount else {
                return .templateInvalid(
                    message: "sceneir: node '\(node.id)' has in (\(inFrame)) out of range [0, \(frameCount)]"
                )
            }
        }

        // Validate out is within frameCount (if specified)
        if let outFrame = node.out {
            guard outFrame >= 0 && outFrame <= frameCount else {
                return .templateInvalid(
                    message: "sceneir: node '\(node.id)' has out (\(outFrame)) out of range [0, \(frameCount)]"
                )
            }
        }

        // Validate payload based on node type
        if let error = validateNodePayload(node, resources: resources) {
            return error
        }

        // Validate masks (if present)
        if let error = validateMasks(node) {
            return error
        }

        // Validate matte (if present)
        if let error = validateMatte(node, allNodeIds: allNodeIds) {
            return error
        }

        return nil
    }

    private static func validateNodePayload(_ node: SceneIRNode, resources: SceneIRResources?) -> ImportError? {
        switch node.ty {
        case .image:
            // Image node MUST have res field
            guard let payload = node.payload,
                  case .image(let imagePayload) = payload else {
                return .templateInvalid(
                    message: "sceneir: image node '\(node.id)' missing required 'res' field"
                )
            }
            // Check that resource exists (if resources provided)
            if let resources = resources,
               let images = resources.images {
                if images[imagePayload.res] == nil {
                    return .templateInvalid(
                        message: "sceneir: image node '\(node.id)' references non-existent resource '\(imagePayload.res)'"
                    )
                }
            }

        case .precomp:
            // Precomp node MUST have ref field
            guard let payload = node.payload,
                  case .precomp(let precompPayload) = payload else {
                return .templateInvalid(
                    message: "sceneir: precomp node '\(node.id)' missing required 'ref' field"
                )
            }
            // Check that resource exists (if resources provided)
            if let resources = resources,
               let precomps = resources.precomps {
                if precomps[precompPayload.ref] == nil {
                    return .templateInvalid(
                        message: "sceneir: precomp node '\(node.id)' references non-existent precomp '\(precompPayload.ref)'"
                    )
                }
            }
            // PR#18: Precomp node MUST have time field, and it must be constant 0.0
            guard let time = node.time else {
                return .templateInvalid(
                    message: "sceneir: precomp node '\(node.id)' missing required 'time' field"
                )
            }
            // time must be constant (t == "float", v == 0.0, k == nil)
            guard time.t == "float",
                  time.v == 0.0,
                  time.k == nil || time.k!.isEmpty else {
                return .templateInvalid(
                    message: "sceneir: precomp node '\(node.id)' time must be constant 0.0"
                )
            }

        case .shape:
            // Shape node MUST have path and fill fields
            guard let payload = node.payload,
                  case .shape(let shapePayload) = payload else {
                return .templateInvalid(
                    message: "sceneir: shape node '\(node.id)' missing required 'path' and 'fill' fields"
                )
            }
            // Validate path is present
            guard shapePayload.path != nil else {
                return .templateInvalid(
                    message: "sceneir: shape node '\(node.id)' missing required 'path' field"
                )
            }
            // Validate fill is present
            guard shapePayload.fill != nil else {
                return .templateInvalid(
                    message: "sceneir: shape node '\(node.id)' missing required 'fill' field"
                )
            }

        case .group, .null:
            // No specific payload validation for these types
            break
        }

        return nil
    }

    // MARK: - Masks Validation

    private static func validateMasks(_ node: SceneIRNode) -> ImportError? {
        guard let masks = node.masks else {
            return nil
        }

        // Each mask must have a valid path
        for (index, mask) in masks.enumerated() {
            // Validate path has data (constant or keyframes)
            if mask.path.v == nil && (mask.path.k == nil || mask.path.k!.isEmpty) {
                return .templateInvalid(
                    message: "sceneir: node '\(node.id)' mask[\(index)] has no path data"
                )
            }
        }

        return nil
    }

    // MARK: - Matte Validation

    private static func validateMatte(_ node: SceneIRNode, allNodeIds: Set<String>) -> ImportError? {
        guard let matte = node.matte else {
            return nil
        }

        // Matte ref must point to existing node
        guard allNodeIds.contains(matte.ref) else {
            return .templateInvalid(
                message: "sceneir: node '\(node.id)' matte references non-existent node '\(matte.ref)'"
            )
        }

        return nil
    }

    // MARK: - RenderOrder Validation

    private static func validateRenderOrder(_ renderOrder: [String], nodes: [SceneIRNode]) -> ImportError? {
        let nodesById = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        let nodeIds = Set(nodesById.keys)

        // Check for duplicates in renderOrder
        var seenIds = Set<String>()
        for id in renderOrder {
            if seenIds.contains(id) {
                return .templateInvalid(
                    message: "sceneir: duplicate id '\(id)' in renderOrder"
                )
            }
            seenIds.insert(id)
        }

        // Check that all ids in renderOrder exist in nodes
        for id in renderOrder {
            guard nodeIds.contains(id) else {
                return .templateInvalid(
                    message: "sceneir: renderOrder contains non-existent node id '\(id)'"
                )
            }
        }

        // PR#22-fixup MUST-3: Check that all ids in renderOrder are renderable
        for id in renderOrder {
            guard let node = nodesById[id] else { continue }
            guard node.ty.isRenderable else {
                return .templateInvalid(
                    message: "sceneir: renderOrder contains non-renderable node '\(id)' (ty: \(node.ty.rawValue))"
                )
            }
        }

        // PR#22-fixup MUST-3: Check that all renderable nodes are in renderOrder
        // Scope: only top-level nodes (sceneIR.nodes), not nested precomp SceneIRs
        let renderableNodes = nodes.filter { $0.ty.isRenderable }
        let renderOrderSet = Set(renderOrder)
        for node in renderableNodes {
            guard renderOrderSet.contains(node.id) else {
                return .templateInvalid(
                    message: "sceneir: renderOrder missing renderable node '\(node.id)'"
                )
            }
        }

        // Validate matte adjacency: matte node MUST immediately precede base node in renderOrder
        // Per SceneIR Spec v1 Section 7.2
        for (index, nodeId) in renderOrder.enumerated() {
            guard let node = nodesById[nodeId], let matte = node.matte else {
                continue
            }

            // Find matte node position in renderOrder
            guard let matteIndex = renderOrder.firstIndex(of: matte.ref) else {
                // Matte node must be in renderOrder
                return .templateInvalid(
                    message: "sceneir: node '\(nodeId)' matte references '\(matte.ref)' which is not in renderOrder"
                )
            }

            // Matte must immediately precede base node
            guard matteIndex == index - 1 else {
                return .templateInvalid(
                    message: "sceneir: node '\(nodeId)' matte '\(matte.ref)' must immediately precede base node in renderOrder"
                )
            }
        }

        return nil
    }
}
