//
//  PreviewCanvas.swift
//  DeviceSmokeApp
//
//  Created by PR#16: Static Preview with placeholder rectangles
//  Updated PR#17: Load real images + correct precomp sizes
//  Updated PR#23-fixup: canvasScale at root level only (no per-node canvasScale)
//  Updated PR#24: Clip MediaBlock content by slotRect (+ cornerRadius best-effort)
//  Updated PR#28: Real shape path rendering (rectangle/ellipse/bezier)
//  Updated PR#29: Masks + Track Matte visualization + epsilon cleanup
//  Updated PR#30: Masks + Matte work inside MediaBlock clip path
//  Updated PR#31: Precomp playback - renderSceneIR() for nested precomps
//  Updated PR#31-fixup: Fix double anchor + keyframe sampling + mask debug logs
//

import SwiftUI

// MARK: - Constants

/// PR#29: Epsilon for comparing near-zero tangent values.
/// Used in buildCGPath to treat very small floats as zero (handles float conversion artifacts).
private let tangentEpsilon: CGFloat = 1e-6

/// PR#29: Debug flags for mask/matte visualization.
/// Set to true to show mask outlines and matte overlays.
private let debugMasks: Bool = true
private let debugMattes: Bool = true

/// PR#31: Debug flag for precomp playback.
/// Set to true to show precomp entry/exit and depth info.
private let debugPrecomp: Bool = true

/// PR#31: Maximum precomp recursion depth to prevent infinite loops.
private let maxPrecompDepth: Int = 8

import SceneIR

// MARK: - PR#32: Keyframe Sampling Helpers (MUST-0: min frame)

/// PR#32: Sample Vec2 track at t=0 (min frame keyframe or constant).
/// MUST-0: If v == nil, use keyframe with minimum f value.
/// Logic: track.v ?? track.k?.min(by: f)?.v ?? default
///
/// - Parameters:
///   - track: The TrackVec2 to sample (may be nil)
///   - defaultValue: Value to use if both .v and .k are nil/empty
/// - Returns: Sampled [Float] value
private func sampleVec2(_ track: TrackVec2?, default defaultValue: [Float]) -> [Float] {
    guard let track = track else { return defaultValue }
    if let v = track.v { return v }
    if let k = track.k, !k.isEmpty, let minKF = k.min(by: { $0.f < $1.f }) {
        return minKF.v
    }
    return defaultValue
}

/// PR#32: Sample Float track at t=0 (min frame keyframe or constant).
/// MUST-0: If v == nil, use keyframe with minimum f value.
/// Logic: track.v ?? track.k?.min(by: f)?.v ?? default
///
/// - Parameters:
///   - track: The TrackFloat to sample (may be nil)
///   - defaultValue: Value to use if both .v and .k are nil/empty
/// - Returns: Sampled Float value
private func sampleFloat(_ track: TrackFloat?, default defaultValue: Float) -> Float {
    guard let track = track else { return defaultValue }
    if let v = track.v { return v }
    if let k = track.k, !k.isEmpty, let minKF = k.min(by: { $0.f < $1.f }) {
        return minKF.v
    }
    return defaultValue
}

/// PR#32: Sample Path track at t=0 (min frame keyframe or constant).
/// MUST-0: If v == nil, use keyframe with minimum f value.
/// Logic: track.v ?? track.k?.min(by: f)?.v ?? nil
///
/// - Parameter track: The TrackPath to sample (may be nil)
/// - Returns: Sampled PathValue or nil if track is nil/empty
private func samplePath(_ track: TrackPath?) -> PathValue? {
    guard let track = track else { return nil }
    if let v = track.v { return v }
    if let k = track.k, !k.isEmpty, let minKF = k.min(by: { $0.f < $1.f }) {
        return minKF.v
    }
    return nil
}

// MARK: - Array Safe Subscript

private extension Array {
    subscript(safe index: Int) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

struct PreviewCanvas: View {
    let sceneIR: SceneIR
    let nodeIndex: [String: SceneIRNode]
    let availableSize: CGSize

    /// Resolved images by resource ID (preloaded by parent view)
    let resolvedImages: [String: CGImage]

    // Computed scale to fit canvas in available size (aspectFit)
    private var canvasScale: CGFloat {
        let canvasWidth = CGFloat(sceneIR.canvas.width)
        let canvasHeight = CGFloat(sceneIR.canvas.height)

        let scaleX = availableSize.width / canvasWidth
        let scaleY = availableSize.height / canvasHeight

        return min(scaleX, scaleY) * 0.95 // 5% padding
    }

    private var canvasSize: CGSize {
        CGSize(
            width: CGFloat(sceneIR.canvas.width) * canvasScale,
            height: CGFloat(sceneIR.canvas.height) * canvasScale
        )
    }

    var body: some View {
        VStack {
            // Canvas info
            Text("Canvas: \(sceneIR.canvas.width)x\(sceneIR.canvas.height) @ \(Int(canvasScale * 100))%")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 8)

            // Canvas with nodes
            ZStack {
                // Canvas background
                Rectangle()
                    .fill(Color.black.opacity(0.1))
                    .frame(width: canvasSize.width, height: canvasSize.height)
                    .overlay(
                        Rectangle()
                            .stroke(Color.gray, lineWidth: 1)
                    )

                // Draw nodes using Canvas in renderOrder (back to front)
                Canvas { context, size in
                    // PR#32: Use universal renderSceneIR for root scene
                    // Root level gets canvasScale as rootParentTransform
                    // Root level gets ResourceContext from sceneIR
                    let rootParentTransform = Mat3.scale(x: canvasScale, y: canvasScale)
                    let rootResourcesCtx = ResourceContext.from(sceneIR: sceneIR)
                    renderSceneIR(
                        sceneIR: sceneIR,
                        context: context,
                        rootParentTransform: rootParentTransform,
                        depth: 0,
                        resourcesCtx: rootResourcesCtx
                    )
                }
                .frame(width: canvasSize.width, height: canvasSize.height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Legend
            HStack(spacing: 16) {
                legendItem(color: .blue, label: "image")
                legendItem(color: .purple, label: "precomp")
                legendItem(color: .orange, label: "shape")
            }
            .font(.caption2)
            .padding(.bottom, 8)
        }
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color.opacity(0.3))
                .frame(width: 12, height: 12)
                .overlay(Rectangle().stroke(color, lineWidth: 1))
            Text(label)
                .foregroundColor(.secondary)
        }
    }

    // MARK: - PR#29: Matte Node Detection

    /// Build set of node IDs that serve as matte for another node.
    /// A node is a matte if any subsequent node in renderOrder references it via matte.ref.
    private func buildMatteNodeIds() -> Set<String> {
        var matteIds = Set<String>()
        for nodeId in sceneIR.renderOrder {
            guard let node = nodeIndex[nodeId],
                  let matte = node.matte else {
                continue
            }
            matteIds.insert(matte.ref)
        }
        return matteIds
    }

    /// PR#31: Build set of matte node IDs for a given sceneIR and nodeIndex.
    private func buildMatteNodeIds(for sceneIR: SceneIR, nodeIndex: [String: SceneIRNode]) -> Set<String> {
        var matteIds = Set<String>()
        for nodeId in sceneIR.renderOrder {
            guard let node = nodeIndex[nodeId],
                  let matte = node.matte else {
                continue
            }
            matteIds.insert(matte.ref)
        }
        return matteIds
    }

    // MARK: - PR#32: Universal SceneIR Renderer

    /// PR#32: Render a SceneIR (root or nested precomp).
    /// This is the universal render function used for both root scene and nested precomps.
    ///
    /// Key design decisions:
    /// - Each sceneIR gets its own LOCAL nodeIndex (node IDs can collide between precomps)
    /// - For root: rootParentTransform = scale(canvasScale), resourcesCtx = from(sceneIR)
    /// - For nested precomp: rootParentTransform = .identity, resourcesCtx = merged from parent
    /// - maxPrecompDepth guard prevents infinite recursion
    /// - ResourceContext merged at entry: parent + local (local wins)
    ///
    /// - Parameters:
    ///   - sceneIR: The SceneIR to render (root or nested)
    ///   - context: The GraphicsContext to draw into
    ///   - rootParentTransform: Transform applied to root-level nodes of this sceneIR
    ///   - depth: Current precomp nesting depth (0 for root)
    ///   - resourcesCtx: Resource context from parent (merged with local at entry)
    private func renderSceneIR(
        sceneIR targetSceneIR: SceneIR,
        context: GraphicsContext,
        rootParentTransform: Mat3,
        depth: Int,
        resourcesCtx: ResourceContext
    ) {
        // PR#32: Guard against infinite recursion
        if depth > maxPrecompDepth {
            if debugPrecomp {
                print("[PR#32] Depth limit exceeded: depth=\(depth) > max=\(maxPrecompDepth)")
            }
            // Draw placeholder for exceeded depth
            let placeholder = Path(CGRect(x: -50, y: -50, width: 100, height: 100))
            var ctx = context
            ctx.fill(placeholder, with: .color(.red.opacity(0.3)))
            return
        }

        // PR#32: Merge parent context with local resources (local wins)
        let resourcesCtxMerged = resourcesCtx.merged(with: targetSceneIR)

        // PR#32: Debug log for resource merge
        if debugPrecomp {
            print("[RES] depth=\(depth) merge imagesCount=\(resourcesCtxMerged.images.count), precompsCount=\(resourcesCtxMerged.precomps.count), localImages=\(targetSceneIR.resources?.images?.count ?? 0), localPrecomps=\(targetSceneIR.resources?.precomps?.count ?? 0)")
        }

        if debugPrecomp && depth > 0 {
            print("[PR#32] Entering precomp depth=\(depth), nodes=\(targetSceneIR.renderOrder.count)")
        }

        // PR#32: Build LOCAL nodeIndex for this sceneIR
        // Important: don't use self.nodeIndex as node IDs can collide between precomps
        var localNodeIndex: [String: SceneIRNode] = [:]
        for node in targetSceneIR.nodes {
            localNodeIndex[node.id] = node
        }

        // Build world transform cache for this sceneIR
        var worldTransformCache: [String: Mat3] = [:]

        // Build set of matte node IDs for this sceneIR
        let matteNodeIds = buildMatteNodeIds(for: targetSceneIR, nodeIndex: localNodeIndex)

        // Draw in renderOrder (back to front)
        var i = 0
        while i < targetSceneIR.renderOrder.count {
            let nodeId = targetSceneIR.renderOrder[i]
            guard let node = localNodeIndex[nodeId] else {
                i += 1
                continue
            }

            // PR#29: Check if this node is a matte for the next node (skip direct drawing)
            if matteNodeIds.contains(nodeId) {
                if debugMattes {
                    let worldTransform = computeWorldTransformForSceneIR(
                        for: node,
                        nodeIndex: localNodeIndex,
                        rootParentTransform: rootParentTransform,
                        cache: &worldTransformCache
                    )
                    drawMatteDebugOverlay(context: context, node: node, transform: worldTransform, resourcesCtx: resourcesCtxMerged, depth: depth)
                }
                i += 1
                continue
            }

            // PR#30: First determine clipInfo (before checking matte)
            let clipInfo = getMediaBlockClipInfoForSceneIR(
                for: node,
                nodeIndex: localNodeIndex,
                rootParentTransform: rootParentTransform,
                cache: &worldTransformCache
            )

            // PR#30: Check if this node has a track matte
            if let matte = node.matte,
               let matteNode = localNodeIndex[matte.ref] {
                if let clipInfo = clipInfo {
                    drawNodeWithClipAndMatteForSceneIR(
                        context: context,
                        contentNode: node,
                        clipInfo: clipInfo,
                        matteNode: matteNode,
                        matteMode: matte.mode,
                        nodeIndex: localNodeIndex,
                        rootParentTransform: rootParentTransform,
                        resourcesCtx: resourcesCtxMerged,
                        depth: depth,
                        cache: &worldTransformCache
                    )
                } else {
                    let worldTransform = computeWorldTransformForSceneIR(
                        for: node,
                        nodeIndex: localNodeIndex,
                        rootParentTransform: rootParentTransform,
                        cache: &worldTransformCache
                    )
                    let matteTransform = computeWorldTransformForSceneIR(
                        for: matteNode,
                        nodeIndex: localNodeIndex,
                        rootParentTransform: rootParentTransform,
                        cache: &worldTransformCache
                    )
                    drawNodeWithMatteForSceneIR(
                        context: context,
                        contentNode: node,
                        contentTransform: worldTransform,
                        matteNode: matteNode,
                        matteTransform: matteTransform,
                        matteMode: matte.mode,
                        resourcesCtx: resourcesCtxMerged,
                        depth: depth
                    )
                }
                i += 1
                continue
            }

            // No matte - check clip
            if let clipInfo = clipInfo {
                drawNodeWithClipForSceneIR(
                    context: context,
                    node: node,
                    clipInfo: clipInfo,
                    nodeIndex: localNodeIndex,
                    rootParentTransform: rootParentTransform,
                    resourcesCtx: resourcesCtxMerged,
                    depth: depth,
                    cache: &worldTransformCache
                )
            } else {
                let worldTransform = computeWorldTransformForSceneIR(
                    for: node,
                    nodeIndex: localNodeIndex,
                    rootParentTransform: rootParentTransform,
                    cache: &worldTransformCache
                )
                drawNodeWithMasksForSceneIR(
                    context: context,
                    node: node,
                    transform: worldTransform,
                    resourcesCtx: resourcesCtxMerged,
                    depth: depth
                )
            }
            i += 1
        }

        if debugPrecomp && depth > 0 {
            print("[PR#32] Exiting precomp depth=\(depth)")
        }
    }

    // MARK: - PR#31: SceneIR-aware Helper Functions

    /// PR#31: Compute world transform for a node within a specific sceneIR.
    private func computeWorldTransformForSceneIR(
        for node: SceneIRNode,
        nodeIndex: [String: SceneIRNode],
        rootParentTransform: Mat3,
        cache: inout [String: Mat3]
    ) -> Mat3 {
        if let cached = cache[node.id] {
            return cached
        }

        let parentWorld: Mat3
        if let parentId = node.parent, let parentNode = nodeIndex[parentId] {
            parentWorld = computeWorldTransformForSceneIR(
                for: parentNode,
                nodeIndex: nodeIndex,
                rootParentTransform: rootParentTransform,
                cache: &cache
            )
        } else {
            // Root-level node uses rootParentTransform
            parentWorld = rootParentTransform
        }

        let worldTransform = computeLocalTransform(node, parentTransform: parentWorld)
        cache[node.id] = worldTransform
        return worldTransform
    }

    /// PR#31: Get MediaBlock clip info for a node within a specific sceneIR.
    private func getMediaBlockClipInfoForSceneIR(
        for node: SceneIRNode,
        nodeIndex: [String: SceneIRNode],
        rootParentTransform: Mat3,
        cache: inout [String: Mat3]
    ) -> MediaBlockClipInfo? {
        let nodeId = node.id
        guard nodeId.hasPrefix("img_") || nodeId.hasPrefix("pc_") else {
            return nil
        }

        guard let parentId = node.parent, parentId.hasPrefix("mb_") else {
            return nil
        }

        guard let containerNode = nodeIndex[parentId] else {
            return nil
        }

        guard let ext = containerNode.ext,
              let slotWStr = ext["slotW"],
              let slotHStr = ext["slotH"],
              let slotW = Double(slotWStr),
              let slotH = Double(slotHStr),
              slotW > 0, slotH > 0 else {
            return nil
        }

        let cornerRadius: CGFloat
        if let rStr = ext["slotR"] ?? ext["cornerRadius"] ?? ext["cr"],
           let r = Double(rStr), r > 0 {
            cornerRadius = CGFloat(r)
        } else {
            cornerRadius = 0
        }

        let containerWorld = computeWorldTransformForSceneIR(
            for: containerNode,
            nodeIndex: nodeIndex,
            rootParentTransform: rootParentTransform,
            cache: &cache
        )

        let nodeLocal = computeLocalTransform(node, parentTransform: .identity)

        return MediaBlockClipInfo(
            containerWorld: containerWorld,
            nodeLocal: nodeLocal,
            slotW: CGFloat(slotW),
            slotH: CGFloat(slotH),
            cornerRadius: cornerRadius
        )
    }

    /// PR#32: Get node visual info using merged ResourceContext.
    /// INV-3: Size from ImageResource.w/h or precomp canvas only.
    /// Fallback: 100x100 with .red color (visible in smoke test).
    private func nodeVisualInfoForSceneIR(_ node: SceneIRNode, resourcesCtx: ResourceContext, depth: Int) -> (size: CGSize, color: Color) {
        // Filter: only log for specific nodes (pc_block-*, l_1, img_block-*)
        let shouldLog = debugMasks && (
            node.id.hasPrefix("pc_block") ||
            node.id.hasPrefix("img_block") ||
            node.id == "l_1"
        )

        switch node.ty {
        case .image:
            if let payload = node.payload,
               case .image(let img) = payload {
                // PR#32: Lookup via merged ResourceContext
                if let resource = resourcesCtx.images[img.res] {
                    let size = CGSize(width: CGFloat(resource.w), height: CGFloat(resource.h))
                    if shouldLog {
                        print("[VIS] depth=\(depth) node=\(node.id) ty=image res=\(img.res) foundInCtx=true size=\(Int(size.width))x\(Int(size.height)) fallback=false")
                    }
                    return (size, .blue)
                }
                // FALLBACK: resource not found - use .red to make it visible
                let fallbackSize = CGSize(width: 100, height: 100)
                if shouldLog {
                    print("[VIS] depth=\(depth) node=\(node.id) ty=image res=\(img.res) foundInCtx=false size=100x100 fallback=true")
                }
                return (fallbackSize, .red)
            }
            return (CGSize(width: 100, height: 100), .red)

        case .precomp:
            if let payload = node.payload,
               case .precomp(let pc) = payload {
                // PR#32: Lookup via merged ResourceContext
                if let precompResource = resourcesCtx.precomps[pc.ref] {
                    let w = precompResource.sceneIR.canvas.width
                    let h = precompResource.sceneIR.canvas.height
                    let size = CGSize(width: CGFloat(w), height: CGFloat(h))
                    if shouldLog {
                        print("[VIS] depth=\(depth) node=\(node.id) ty=precomp res=\(pc.ref) foundInCtx=true size=\(w)x\(h) fallback=false")
                    }
                    return (size, .purple)
                }
                // FALLBACK: resource not found - use .red to make it visible
                let fallbackSize = CGSize(width: 100, height: 100)
                if shouldLog {
                    print("[VIS] depth=\(depth) node=\(node.id) ty=precomp res=\(pc.ref) foundInCtx=false size=100x100 fallback=true")
                }
                return (fallbackSize, .red)
            }
            return (CGSize(width: 100, height: 100), .red)

        case .shape:
            return (CGSize(width: 50, height: 50), .orange)

        case .group, .null:
            return (.zero, .clear)
        }
    }

    /// PR#32: Draw node with masks using ResourceContext.
    private func drawNodeWithMasksForSceneIR(
        context: GraphicsContext,
        node: SceneIRNode,
        transform: Mat3,
        resourcesCtx: ResourceContext,
        depth: Int
    ) {
        guard let masks = node.masks, !masks.isEmpty else {
            drawNodeForSceneIR(context: context, node: node, transform: transform, resourcesCtx: resourcesCtx, depth: depth)
            return
        }

        // PR#32: [MASK] log format per tech lead spec
        let shouldLogMask = debugMasks && (
            node.id.hasPrefix("pc_block") ||
            node.id.hasPrefix("img_block") ||
            node.id == "l_1"
        )
        if shouldLogMask {
            let (size, _) = nodeVisualInfoForSceneIR(node, resourcesCtx: resourcesCtx, depth: depth)
            let contentRect = localRectForNodeContent(node, size: size)
            // PR#32: Use samplePath for mask bounds
            let firstMaskPath = masks.first.flatMap { samplePath($0.path) }
            let maskBounds: CGRect
            if let pathValue = firstMaskPath {
                let cgPath = buildCGPath(from: pathValue)
                maskBounds = cgPath.boundingBoxOfPath
            } else {
                maskBounds = .zero
            }
            let intersects = contentRect.intersects(maskBounds)
            print("[MASK] depth=\(depth) node=\(node.id) masksCount=\(masks.count) sampledPath=\(firstMaskPath != nil) maskBounds=\(maskBounds) contentRect=\(contentRect) intersects=\(intersects)")
        }

        context.drawLayer { layerContext in
            var ctx = layerContext
            ctx.concatenate(transform.cgAffineTransform)

            var debugCtx = layerContext
            debugCtx.concatenate(transform.cgAffineTransform)
            applyMasks(to: &ctx, masks: masks, debugContext: debugCtx)

            // DEBUG TEST 1: Green fill to verify clip is working
            // If clip works → green only inside mask. If green fills all → clip lost.
            if debugMasks {
                ctx.fill(
                    Path(CGRect(x: -10000, y: -10000, width: 20000, height: 20000)),
                    with: .color(.green.opacity(0.25))
                )
            }

            // DEBUG TEST 2: Outline mask (RED) and contentRect (BLUE) in same ctx
            if debugMasks {
                // Mask path outline (RED)
                for mask in masks where mask.op == .add {
                    if let pathValue = samplePath(mask.path) {
                        let cgPath = buildCGPath(from: pathValue)
                        ctx.stroke(Path(cgPath), with: .color(.red), lineWidth: 2)
                    }
                }

                // Content rect outline (BLUE)
                let (size, _) = nodeVisualInfoForSceneIR(node, resourcesCtx: resourcesCtx, depth: depth)
                let contentRect = localRectForNodeContent(node, size: size)
                ctx.stroke(Path(contentRect), with: .color(.blue), lineWidth: 2)
            }

            drawNodeContentForSceneIR(context: &ctx, node: node, resourcesCtx: resourcesCtx, depth: depth)
        }

        if debugMasks {
            for mask in masks where mask.op == .add {
                // PR#32: Use samplePath for debug outline
                guard let pathValue = samplePath(mask.path) else { continue }
                let cgPath = buildCGPath(from: pathValue)
                var ctx = context
                ctx.concatenate(transform.cgAffineTransform)
                ctx.stroke(Path(cgPath), with: .color(.cyan.opacity(0.8)), lineWidth: 1)
            }
        }
    }

    /// PR#32: Draw node using ResourceContext.
    private func drawNodeForSceneIR(
        context: GraphicsContext,
        node: SceneIRNode,
        transform: Mat3,
        resourcesCtx: ResourceContext,
        depth: Int
    ) {
        if node.ty == .shape {
            drawShape(context: context, node: node, transform: transform)
            return
        }

        // PR#32: Handle precomp nodes - render nested sceneIR via ResourceContext
        if node.ty == .precomp {
            if let payload = node.payload,
               case .precomp(let pcPayload) = payload,
               let precompResource = resourcesCtx.precomps[pcPayload.ref] {
                // PR#32: [PC] log for precomp lookup
                if debugPrecomp {
                    let w = precompResource.sceneIR.canvas.width
                    let h = precompResource.sceneIR.canvas.height
                    print("[PC] depth=\(depth) node=\(node.id) ref=\(pcPayload.ref) foundInCtx=true nestedCanvas=\(w)x\(h)")
                }

                // Apply node's world transform, then render nested sceneIR
                var ctx = context
                ctx.concatenate(transform.cgAffineTransform)

                // PR#32: Nested precomp uses .identity as rootParentTransform
                // Pass resourcesCtx (already merged) for resource lookup chain
                renderSceneIR(
                    sceneIR: precompResource.sceneIR,
                    context: ctx,
                    rootParentTransform: .identity,
                    depth: depth + 1,
                    resourcesCtx: resourcesCtx
                )
                return
            } else {
                // Missing precomp resource - draw placeholder
                if debugPrecomp {
                    let ref = (node.payload.flatMap { if case .precomp(let pc) = $0 { return pc.ref } else { return nil } }) ?? "unknown"
                    print("[PC] depth=\(depth) node=\(node.id) ref=\(ref) foundInCtx=false nestedCanvas=N/A")
                }
            }
        }

        let (size, color) = nodeVisualInfoForSceneIR(node, resourcesCtx: resourcesCtx, depth: depth)
        guard size.width > 0 && size.height > 0 else { return }

        let localRect = localRectForNodeContent(node, size: size)
        let corners = transform.transform(rect: localRect)

        if node.ty == .image,
           let payload = node.payload,
           case .image(let img) = payload,
           let cgImage = resolvedImages[img.res] {
            drawImage(context: context, cgImage: cgImage, transform: transform, localRect: localRect)
        } else {
            drawPlaceholder(context: context, corners: corners, color: color)
        }

        let center = CGPoint(
            x: (corners[0].x + corners[2].x) / 2,
            y: (corners[0].y + corners[2].y) / 2
        )
        let screenWidth = abs(corners[1].x - corners[0].x)
        let screenHeight = abs(corners[3].y - corners[0].y)
        let hasImage = node.ty == .image && resolvedImages[getImageResId(node)] != nil
        if !hasImage && screenWidth > 40 && screenHeight > 20 {
            let text = Text(node.id).font(.system(size: 8)).foregroundColor(color)
            context.draw(text, at: center, anchor: .center)
        }
    }

    /// PR#32: Draw node content using ResourceContext.
    private func drawNodeContentForSceneIR(
        context ctx: inout GraphicsContext,
        node: SceneIRNode,
        resourcesCtx: ResourceContext,
        depth: Int
    ) {
        if node.ty == .shape {
            if let payload = node.payload,
               case .shape(let shapePayload) = payload,
               let trackPath = shapePayload.path,
               let pathValue = trackPath.v {
                let cgPath = buildCGPath(from: pathValue)
                let swiftUIPath = Path(cgPath)

                let fillColor: Color
                let fillOpacity: CGFloat
                if let fill = shapePayload.fill {
                    let colorValues = fill.color.v ?? [1, 1, 1, 1]
                    let r = CGFloat(colorValues.count > 0 ? colorValues[0] : 1)
                    let g = CGFloat(colorValues.count > 1 ? colorValues[1] : 1)
                    let b = CGFloat(colorValues.count > 2 ? colorValues[2] : 1)
                    let a = CGFloat(colorValues.count > 3 ? colorValues[3] : 1)
                    fillColor = Color(red: r, green: g, blue: b).opacity(Double(a))
                    fillOpacity = CGFloat(fill.opacity?.v ?? 1.0)
                } else {
                    fillColor = .orange
                    fillOpacity = 1.0
                }
                ctx.fill(swiftUIPath, with: .color(fillColor.opacity(Double(fillOpacity))))
            }
            return
        }

        // PR#32: Handle precomp nodes - render nested sceneIR via ResourceContext
        if node.ty == .precomp {
            if let payload = node.payload,
               case .precomp(let pcPayload) = payload,
               let precompResource = resourcesCtx.precomps[pcPayload.ref] {
                // PR#32: Nested precomp rendered with .identity rootParentTransform
                // Context is already transformed to node's local space
                // Pass resourcesCtx for resource lookup chain
                renderSceneIR(
                    sceneIR: precompResource.sceneIR,
                    context: ctx,
                    rootParentTransform: .identity,
                    depth: depth + 1,
                    resourcesCtx: resourcesCtx
                )
                return
            } else {
                // Missing precomp - draw placeholder
                if debugPrecomp {
                    let ref = (node.payload.flatMap { if case .precomp(let pc) = $0 { return pc.ref } else { return nil } }) ?? "unknown"
                    print("[PR#32] Missing precomp resource ref=\(ref)")
                }
            }
        }

        let (size, color) = nodeVisualInfoForSceneIR(node, resourcesCtx: resourcesCtx, depth: depth)
        guard size.width > 0 && size.height > 0 else { return }

        let localRect = localRectForNodeContent(node, size: size)

        if node.ty == .image,
           let payload = node.payload,
           case .image(let img) = payload,
           let cgImage = resolvedImages[img.res] {
            let image = Image(decorative: cgImage, scale: 1.0)
            ctx.draw(image, in: localRect)
        } else {
            let rect = Path(localRect)
            ctx.fill(rect, with: .color(color.opacity(0.3)))
            ctx.stroke(rect, with: .color(color), lineWidth: 1)
        }
    }

    /// PR#32: Draw node with slot clipping using ResourceContext.
    private func drawNodeWithClipForSceneIR(
        context: GraphicsContext,
        node: SceneIRNode,
        clipInfo: MediaBlockClipInfo,
        nodeIndex: [String: SceneIRNode],
        rootParentTransform: Mat3,
        resourcesCtx: ResourceContext,
        depth: Int,
        cache: inout [String: Mat3]
    ) {
        let (size, color) = nodeVisualInfoForSceneIR(node, resourcesCtx: resourcesCtx, depth: depth)

        // PR#32: [MBCLIP] log format per tech lead spec
        let shouldLogClip = debugMasks && (
            node.id.hasPrefix("pc_block") ||
            node.id.hasPrefix("img_block") ||
            node.id == "l_1"
        )
        let slotRect = CGRect(
            x: -clipInfo.slotW / 2,
            y: -clipInfo.slotH / 2,
            width: clipInfo.slotW,
            height: clipInfo.slotH
        )
        if shouldLogClip {
            print("[MBCLIP] depth=\(depth) node=\(node.id)")
            print("         containerWorld=\(clipInfo.containerWorld)")
            print("         nodeLocal=\(clipInfo.nodeLocal)")
            print("         slotRect=\(slotRect)")
        }

        context.drawLayer { layerContext in
            var ctx = layerContext
            ctx.concatenate(clipInfo.containerWorld.cgAffineTransform)

            let clipRect = CGRect(
                x: -clipInfo.slotW / 2,
                y: -clipInfo.slotH / 2,
                width: clipInfo.slotW,
                height: clipInfo.slotH
            )

            let slotPath: Path
            if clipInfo.cornerRadius > 0 {
                slotPath = Path(roundedRect: clipRect, cornerRadius: clipInfo.cornerRadius)
            } else {
                slotPath = Path(clipRect)
            }

            ctx.clip(to: slotPath)
            ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)

            if let masks = node.masks, !masks.isEmpty {
                // PR#32: Debug log for mask verification in precomp (clipped path)
                if debugPrecomp || debugMasks {
                    print("[PR#32] applyMasks (clipped): nodeId=\(node.id), ty=\(node.ty), masksCount=\(masks.count), depth=\(depth), parentId=\(node.parent ?? "nil")")
                }
                var debugCtx = layerContext
                debugCtx.concatenate(clipInfo.containerWorld.cgAffineTransform)
                debugCtx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                applyMasks(to: &ctx, masks: masks, debugContext: debugCtx)
            }

            guard size.width > 0 && size.height > 0 else { return }
            let localRect = localRectForNodeContent(node, size: size)

            // PR#32: Handle precomp playback via ResourceContext
            if node.ty == .precomp {
                if let payload = node.payload,
                   case .precomp(let pcPayload) = payload,
                   let precompResource = resourcesCtx.precomps[pcPayload.ref] {
                    renderSceneIR(
                        sceneIR: precompResource.sceneIR,
                        context: ctx,
                        rootParentTransform: .identity,
                        depth: depth + 1,
                        resourcesCtx: resourcesCtx
                    )
                    return
                }
            }

            if node.ty == .image,
               let payload = node.payload,
               case .image(let img) = payload,
               let cgImage = resolvedImages[img.res] {
                let image = Image(decorative: cgImage, scale: 1.0)
                ctx.draw(image, in: localRect)
            } else {
                let rect = Path(localRect)
                ctx.fill(rect, with: .color(color.opacity(0.25)))
                ctx.stroke(rect, with: .color(color), lineWidth: 1)

                let centerX = localRect.midX
                let centerY = localRect.midY
                let text = Text(node.id).font(.system(size: 8)).foregroundColor(color)
                ctx.draw(text, at: CGPoint(x: centerX, y: centerY), anchor: .center)
            }
        }

        if debugMasks, let masks = node.masks {
            for mask in masks where mask.op == .add {
                // PR#32: Use samplePath for debug outline
                guard let pathValue = samplePath(mask.path) else { continue }
                let cgPath = buildCGPath(from: pathValue)
                var ctx = context
                ctx.concatenate(clipInfo.containerWorld.cgAffineTransform)
                ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                ctx.stroke(Path(cgPath), with: .color(.cyan.opacity(0.8)), lineWidth: 1)
            }
        }
    }

    /// PR#32: Draw node with track matte using ResourceContext.
    private func drawNodeWithMatteForSceneIR(
        context: GraphicsContext,
        contentNode: SceneIRNode,
        contentTransform: Mat3,
        matteNode: SceneIRNode,
        matteTransform: Mat3,
        matteMode: MatteMode,
        resourcesCtx: ResourceContext,
        depth: Int
    ) {
        context.drawLayer { layerContext in
            drawNodeWithMasksForSceneIR(
                context: layerContext,
                node: contentNode,
                transform: contentTransform,
                resourcesCtx: resourcesCtx,
                depth: depth
            )

            var matteCtx = layerContext
            switch matteMode {
            case .alpha:
                matteCtx.blendMode = .destinationIn
            case .inverted:
                matteCtx.blendMode = .destinationOut
            }

            drawNodeForSceneIR(
                context: matteCtx,
                node: matteNode,
                transform: matteTransform,
                resourcesCtx: resourcesCtx,
                depth: depth
            )
        }

        if debugMattes {
            drawMatteDebugOverlay(context: context, node: matteNode, transform: matteTransform, resourcesCtx: resourcesCtx, depth: depth)
        }
    }

    /// PR#32: Draw node with both slot clipping AND track matte using ResourceContext.
    private func drawNodeWithClipAndMatteForSceneIR(
        context: GraphicsContext,
        contentNode: SceneIRNode,
        clipInfo: MediaBlockClipInfo,
        matteNode: SceneIRNode,
        matteMode: MatteMode,
        nodeIndex: [String: SceneIRNode],
        rootParentTransform: Mat3,
        resourcesCtx: ResourceContext,
        depth: Int,
        cache: inout [String: Mat3]
    ) {
        if contentNode.parent != matteNode.parent {
            if debugMattes {
                print("[PR#32] Warning: matte hierarchy invalid")
            }
            drawNodeWithClipForSceneIR(
                context: context,
                node: contentNode,
                clipInfo: clipInfo,
                nodeIndex: nodeIndex,
                rootParentTransform: rootParentTransform,
                resourcesCtx: resourcesCtx,
                depth: depth,
                cache: &cache
            )
            return
        }

        let matteLocalToContainer = computeLocalTransform(matteNode, parentTransform: .identity)

        context.drawLayer { outerLayer in
            var clippedCtx = outerLayer
            clippedCtx.concatenate(clipInfo.containerWorld.cgAffineTransform)

            let clipRect = CGRect(
                x: -clipInfo.slotW / 2,
                y: -clipInfo.slotH / 2,
                width: clipInfo.slotW,
                height: clipInfo.slotH
            )
            let slotPath: Path
            if clipInfo.cornerRadius > 0 {
                slotPath = Path(roundedRect: clipRect, cornerRadius: clipInfo.cornerRadius)
            } else {
                slotPath = Path(clipRect)
            }
            clippedCtx.clip(to: slotPath)

            clippedCtx.drawLayer { matteLayer in
                var contentCtx = matteLayer
                contentCtx.concatenate(clipInfo.nodeLocal.cgAffineTransform)

                if let masks = contentNode.masks, !masks.isEmpty {
                    var debugCtx = matteLayer
                    debugCtx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                    applyMasks(to: &contentCtx, masks: masks, debugContext: debugCtx)
                }

                drawNodeContentForSceneIR(context: &contentCtx, node: contentNode, resourcesCtx: resourcesCtx, depth: depth)

                var matteCtx = matteLayer
                switch matteMode {
                case .alpha:
                    matteCtx.blendMode = .destinationIn
                case .inverted:
                    matteCtx.blendMode = .destinationOut
                }
                matteCtx.concatenate(matteLocalToContainer.cgAffineTransform)
                drawNodeContentForSceneIR(context: &matteCtx, node: matteNode, resourcesCtx: resourcesCtx, depth: depth)
            }
        }

        if debugMattes {
            let matteWorldTransform = computeWorldTransformForSceneIR(
                for: matteNode,
                nodeIndex: nodeIndex,
                rootParentTransform: rootParentTransform,
                cache: &cache
            )
            drawMatteDebugOverlay(context: context, node: matteNode, transform: matteWorldTransform, resourcesCtx: resourcesCtx, depth: depth)
        }

        if debugMasks, let masks = contentNode.masks {
            for mask in masks where mask.op == .add {
                // PR#32: Use samplePath for debug outline
                guard let pathValue = samplePath(mask.path) else { continue }
                let cgPath = buildCGPath(from: pathValue)
                var ctx = context
                ctx.concatenate(clipInfo.containerWorld.cgAffineTransform)
                ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                ctx.stroke(Path(cgPath), with: .color(.cyan.opacity(0.8)), lineWidth: 1)
            }
        }
    }

    // MARK: - PR#30: Mask Application Helper

    /// Apply masks to context (sequential clip for add operation).
    /// Returns true if any mask was applied, false if no masks or all skipped.
    ///
    /// PR#30: This helper is used by both drawNodeWithMasks() and drawNodeWithClip()
    /// to avoid code duplication.
    ///
    /// - Parameters:
    ///   - ctx: The graphics context to apply clips to (inout, must already be in local coords)
    ///   - masks: The masks to apply
    ///   - debugContext: Optional context for drawing debug overlays (in same coordinate space)
    /// - Returns: true if at least one mask was applied
    /// PR#32: Apply masks to context using samplePath for keyframed masks.
    @discardableResult
    private func applyMasks(
        to ctx: inout GraphicsContext,
        masks: [Mask],
        debugContext: GraphicsContext? = nil
    ) -> Bool {
        var appliedAnyMask = false

        for mask in masks {
            guard mask.op == .add else {
                // Non-add masks: skip but show in debug
                if debugMasks, let debugCtx = debugContext {
                    var dctx = debugCtx
                    // PR#32: Use samplePath for keyframed masks
                    if let maskPath = samplePath(mask.path) {
                        let cgPath = buildCGPath(from: maskPath)
                        let swiftUIPath = Path(cgPath)
                        // Draw dashed outline for unsupported mask
                        dctx.stroke(
                            swiftUIPath,
                            with: .color(.yellow),
                            style: StrokeStyle(lineWidth: 2, dash: [4, 4])
                        )
                    }
                }
                continue
            }

            // PR#32: Build mask path using samplePath (MUST-0: min frame sampling)
            guard let pathValue = samplePath(mask.path) else { continue }
            let cgPath = buildCGPath(from: pathValue)
            var swiftUIPath = Path(cgPath)

            // Handle inverted mask via even-odd fill
            if mask.isInverted {
                // For inverted: create a large rect and subtract the mask path
                // Use eoFill for proper inversion
                let bounds = swiftUIPath.boundingRect
                let largeRect = bounds.insetBy(dx: -10000, dy: -10000)
                var invertedPath = Path(largeRect)
                invertedPath.addPath(swiftUIPath)
                swiftUIPath = invertedPath
                ctx.clip(to: swiftUIPath, style: FillStyle(eoFill: true))
            } else {
                ctx.clip(to: swiftUIPath)
            }
            appliedAnyMask = true

            // Debug: draw mask outline
            if debugMasks, let debugCtx = debugContext {
                var dctx = debugCtx
                dctx.stroke(
                    Path(cgPath),
                    with: .color(.cyan),
                    lineWidth: 1
                )
            }
        }

        return appliedAnyMask
    }

    // MARK: - PR#24: MediaBlock Clipping

    /// Info needed to clip MediaBlock content by slot bounds.
    private struct MediaBlockClipInfo {
        let containerWorld: Mat3       // mb_* world transform
        let nodeLocal: Mat3            // img_*/pc_* local transform (relative to container)
        let slotW: CGFloat             // slot width in canvas coordinates
        let slotH: CGFloat             // slot height in canvas coordinates
        let cornerRadius: CGFloat      // corner radius (0 if not specified)
    }

    // MARK: - Drawing

    /// PR#32: Compute local transform in canvas coordinates.
    /// PR#31-fixup: Use keyframe sampling for animated tracks.
    ///
    /// Unit model (all values in canvas/resource coordinates, NO per-node canvasScale):
    /// - `p` (position): canvas coordinates (no canvasScale here)
    /// - `s` (scale): local scale (coverScale etc.) (no canvasScale here)
    /// - `a` (anchor): resource pixels (no canvasScale here)
    /// - `r` (rotation): radians
    ///
    /// canvasScale is applied ONCE at root level (see computeWorldTransform).
    ///
    /// Matrix order: M = parent * T(p) * R(r) * S(s) * T(-a)
    private func computeLocalTransform(_ node: SceneIRNode, parentTransform: Mat3) -> Mat3 {
        // PR#31-fixup: Use sampling helpers for keyframed tracks
        // Samples at t=0: track.v ?? track.k?.first?.v ?? default
        let p = sampleVec2(node.tr?.p, default: [0, 0])
        let s = sampleVec2(node.tr?.s, default: [1, 1])
        let r = sampleFloat(node.tr?.r, default: 0)
        let a = sampleVec2(node.tr?.a, default: [0, 0])

        // PR#23-fixup MUST-2: No canvasScale here - it's applied once at root level
        // Position: canvas coordinates
        let px = CGFloat(p.count > 0 ? p[0] : 0)
        let py = CGFloat(p.count > 1 ? p[1] : 0)

        // Scale: local scale only (coverScale etc.)
        let sx = CGFloat(s.count > 0 ? s[0] : 1)
        let sy = CGFloat(s.count > 1 ? s[1] : 1)

        let rotation = CGFloat(r)

        // Anchor: resource pixels
        let ax = CGFloat(a.count > 0 ? a[0] : 0)
        let ay = CGFloat(a.count > 1 ? a[1] : 0)

        // Build transform matrices
        let translateToPosition = Mat3.translate(x: px, y: py)
        let rotate = Mat3.rotate(rotation)
        let scale = Mat3.scale(x: sx, y: sy)
        let translateAnchor = Mat3.translate(x: -ax, y: -ay)

        // Combine: parent * T(p) * R(r) * S(s) * T(-a)
        // Anchor offset is applied in local (resource) space, then scaled by S
        let result = parentTransform * translateToPosition * rotate * scale * translateAnchor

        // DEBUG TEST 3: [XFORM] logs for transform debugging
        // Key question: scale ~1.0 or ~100.0? If s=[100,100] → Lottie uses percentages
        if debugMasks && (node.id.hasPrefix("l_1") || node.id.hasPrefix("img_block") || node.id.hasPrefix("pc_block")) {
            print("[XFORM] node=\(node.id) p=\(p) s=\(s) r=\(r) a=\(a)")
            print("[XFORM] node=\(node.id) localMat=(a:\(result.a), b:\(result.b), c:\(result.c), d:\(result.d), tx:\(result.tx), ty:\(result.ty))")
        }

        return result
    }


    /// Draw actual CGImage with world transform (respects rotation/scale/anchor)
    private func drawImage(context: GraphicsContext, cgImage: CGImage, transform: Mat3, localRect: CGRect) {
        // Create SwiftUI Image from CGImage
        let image = Image(decorative: cgImage, scale: 1.0)

        // Apply world transform and draw in local coordinates
        var ctx = context
        ctx.concatenate(transform.cgAffineTransform)
        ctx.draw(image, in: localRect)
    }

    /// Draw placeholder rectangle
    private func drawPlaceholder(context: GraphicsContext, corners: [CGPoint], color: Color) {
        var path = Path()
        path.move(to: corners[0])
        path.addLine(to: corners[1])
        path.addLine(to: corners[2])
        path.addLine(to: corners[3])
        path.closeSubpath()

        // Fill
        context.fill(path, with: .color(color.opacity(0.3)))

        // Stroke
        context.stroke(path, with: .color(color), lineWidth: 1)
    }

    /// Draw debug overlay for matte node (semi-transparent fill + outline).
    /// PR#32: Draw matte debug overlay using ResourceContext.
    private func drawMatteDebugOverlay(context: GraphicsContext, node: SceneIRNode, transform: Mat3, resourcesCtx: ResourceContext, depth: Int) {
        var ctx = context
        ctx.concatenate(transform.cgAffineTransform)

        if node.ty == .shape,
           let payload = node.payload,
           case .shape(let shapePayload) = payload,
           let trackPath = shapePayload.path,
           let pathValue = trackPath.v {
            let cgPath = buildCGPath(from: pathValue)
            let swiftUIPath = Path(cgPath)
            ctx.fill(swiftUIPath, with: .color(.pink.opacity(0.2)))
            ctx.stroke(swiftUIPath, with: .color(.pink), style: StrokeStyle(lineWidth: 2, dash: [6, 3]))
        } else {
            // Non-shape matte: draw bounding box using ResourceContext
            let (size, _) = nodeVisualInfoForSceneIR(node, resourcesCtx: resourcesCtx, depth: depth)
            guard size.width > 0 && size.height > 0 else { return }
            let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
            let path = Path(rect)
            ctx.fill(path, with: .color(.pink.opacity(0.2)))
            ctx.stroke(path, with: .color(.pink), style: StrokeStyle(lineWidth: 2, dash: [6, 3]))
        }
    }

    // MARK: - PR#28: Shape Path Rendering

    /// Draw shape node using real path from payload.
    /// Builds CGPath from PathValue vertices/tangents and fills with color from FillSpec.
    private func drawShape(context: GraphicsContext, node: SceneIRNode, transform: Mat3) {
        // Get shape payload
        guard let payload = node.payload,
              case .shape(let shapePayload) = payload,
              let trackPath = shapePayload.path,
              let pathValue = trackPath.v else {
            // No path data - fall back to placeholder
            let corners = transform.transform(rect: CGRect(x: -25, y: -25, width: 50, height: 50))
            drawPlaceholder(context: context, corners: corners, color: .orange)
            return
        }

        // Build CGPath from PathValue (in local coordinates)
        let cgPath = buildCGPath(from: pathValue)

        // Get fill color and opacity
        let fillColor: Color
        let fillOpacity: CGFloat
        if let fill = shapePayload.fill {
            let colorValues = fill.color.v ?? [1, 1, 1, 1]
            let r = CGFloat(colorValues.count > 0 ? colorValues[0] : 1)
            let g = CGFloat(colorValues.count > 1 ? colorValues[1] : 1)
            let b = CGFloat(colorValues.count > 2 ? colorValues[2] : 1)
            let a = CGFloat(colorValues.count > 3 ? colorValues[3] : 1)
            fillColor = Color(red: r, green: g, blue: b).opacity(Double(a))
            fillOpacity = CGFloat(fill.opacity?.v ?? 1.0)
        } else {
            fillColor = .orange
            fillOpacity = 1.0
        }

        // Apply world transform and draw
        var ctx = context
        ctx.concatenate(transform.cgAffineTransform)

        // Convert CGPath to SwiftUI Path
        let swiftUIPath = Path(cgPath)

        // Fill with color and opacity
        ctx.fill(swiftUIPath, with: .color(fillColor.opacity(Double(fillOpacity))))
    }

    /// Build CGPath from SceneIR PathValue.
    /// Handles bezier curves with in/out tangents.
    ///
    /// PathValue format:
    /// - p: vertices [[x, y], ...]
    /// - i: in tangents (relative to vertex)
    /// - o: out tangents (relative to vertex)
    /// - c: closed path flag
    private func buildCGPath(from pathValue: PathValue) -> CGPath {
        let path = CGMutablePath()

        let vertices = pathValue.p
        let inTangents = pathValue.i
        let outTangents = pathValue.o
        let closed = pathValue.c

        guard !vertices.isEmpty else { return path }

        // Move to first vertex
        let firstVertex = vertices[0]
        let startPoint = CGPoint(
            x: CGFloat(firstVertex.count > 0 ? firstVertex[0] : 0),
            y: CGFloat(firstVertex.count > 1 ? firstVertex[1] : 0)
        )
        path.move(to: startPoint)

        // Draw curves between consecutive vertices
        for i in 1..<vertices.count {
            let prevVertex = vertices[i - 1]
            let currVertex = vertices[i]

            let prevPoint = CGPoint(
                x: CGFloat(prevVertex.count > 0 ? prevVertex[0] : 0),
                y: CGFloat(prevVertex.count > 1 ? prevVertex[1] : 0)
            )
            let currPoint = CGPoint(
                x: CGFloat(currVertex.count > 0 ? currVertex[0] : 0),
                y: CGFloat(currVertex.count > 1 ? currVertex[1] : 0)
            )

            // Get tangents (relative to their vertices)
            let outTangent = i - 1 < outTangents.count ? outTangents[i - 1] : [0, 0]
            let inTangent = i < inTangents.count ? inTangents[i] : [0, 0]

            // Control points are vertex + tangent (tangents are relative offsets)
            let cp1 = CGPoint(
                x: prevPoint.x + CGFloat(outTangent.count > 0 ? outTangent[0] : 0),
                y: prevPoint.y + CGFloat(outTangent.count > 1 ? outTangent[1] : 0)
            )
            let cp2 = CGPoint(
                x: currPoint.x + CGFloat(inTangent.count > 0 ? inTangent[0] : 0),
                y: currPoint.y + CGFloat(inTangent.count > 1 ? inTangent[1] : 0)
            )

            // PR#29: Check if tangents are near-zero (straight line) using epsilon
            let outX = CGFloat(outTangent[safe: 0] ?? 0)
            let outY = CGFloat(outTangent[safe: 1] ?? 0)
            let inX = CGFloat(inTangent[safe: 0] ?? 0)
            let inY = CGFloat(inTangent[safe: 1] ?? 0)
            let isStraight = abs(outX) < tangentEpsilon &&
                             abs(outY) < tangentEpsilon &&
                             abs(inX) < tangentEpsilon &&
                             abs(inY) < tangentEpsilon

            if isStraight {
                path.addLine(to: currPoint)
            } else {
                path.addCurve(to: currPoint, control1: cp1, control2: cp2)
            }
        }

        // Close path if needed
        if closed && vertices.count > 1 {
            let lastVertex = vertices[vertices.count - 1]
            let firstVertex = vertices[0]

            let lastPoint = CGPoint(
                x: CGFloat(lastVertex.count > 0 ? lastVertex[0] : 0),
                y: CGFloat(lastVertex.count > 1 ? lastVertex[1] : 0)
            )
            let firstPoint = CGPoint(
                x: CGFloat(firstVertex.count > 0 ? firstVertex[0] : 0),
                y: CGFloat(firstVertex.count > 1 ? firstVertex[1] : 0)
            )

            // Get tangents for closing segment
            let outTangent = outTangents.count > 0 ? outTangents[vertices.count - 1] : [0, 0]
            let inTangent = inTangents.count > 0 ? inTangents[0] : [0, 0]

            let cp1 = CGPoint(
                x: lastPoint.x + CGFloat(outTangent.count > 0 ? outTangent[0] : 0),
                y: lastPoint.y + CGFloat(outTangent.count > 1 ? outTangent[1] : 0)
            )
            let cp2 = CGPoint(
                x: firstPoint.x + CGFloat(inTangent.count > 0 ? inTangent[0] : 0),
                y: firstPoint.y + CGFloat(inTangent.count > 1 ? inTangent[1] : 0)
            )

            // PR#29: Check if tangents are near-zero (straight line) using epsilon
            let outX = CGFloat(outTangent[safe: 0] ?? 0)
            let outY = CGFloat(outTangent[safe: 1] ?? 0)
            let inX = CGFloat(inTangent[safe: 0] ?? 0)
            let inY = CGFloat(inTangent[safe: 1] ?? 0)
            let isStraight = abs(outX) < tangentEpsilon &&
                             abs(outY) < tangentEpsilon &&
                             abs(inX) < tangentEpsilon &&
                             abs(inY) < tangentEpsilon

            if isStraight {
                path.closeSubpath()
            } else {
                path.addCurve(to: firstPoint, control1: cp1, control2: cp2)
                path.closeSubpath()
            }
        }

        return path
    }

    // MARK: - PR#29: Build CGPath from Mask

    /// Build CGPath from a Mask's TrackPath.
    /// Uses the same logic as shape path rendering.
    private func buildMaskPath(from mask: Mask, transform: Mat3) -> CGPath? {
        guard let pathValue = mask.path.v else { return nil }
        return buildCGPath(from: pathValue)
    }

    /// Get image resource ID from node
    private func getImageResId(_ node: SceneIRNode) -> String {
        if let payload = node.payload, case .image(let img) = payload {
            return img.res
        }
        return ""
    }

    // MARK: - PR#32: Build Render Plan (for testing)

    /// PR#31: Represents a step in the render plan (for testing traversal without pixel rendering).
    struct RenderStep: Equatable {
        let nodeId: String
        let depth: Int
        let isMatte: Bool
        let isSkippedMatte: Bool  // Node is a matte and skipped from direct drawing
        let hasClip: Bool
        let hasMasks: Bool
    }

    /// PR#32: Build a render plan without actual drawing.
    /// This is used for testing that precomp traversal works correctly.
    ///
    /// - Parameters:
    ///   - sceneIR: The root SceneIR to build plan for
    /// - Returns: Array of RenderStep describing the traversal order
    func buildRenderPlan(sceneIR rootSceneIR: SceneIR) -> [RenderStep] {
        var steps: [RenderStep] = []
        let rootResourcesCtx = ResourceContext.from(sceneIR: rootSceneIR)
        buildRenderPlanRecursive(
            sceneIR: rootSceneIR,
            depth: 0,
            resourcesCtx: rootResourcesCtx,
            steps: &steps
        )
        return steps
    }

    /// PR#32: Build render plan using ResourceContext for precomp lookup.
    private func buildRenderPlanRecursive(
        sceneIR targetSceneIR: SceneIR,
        depth: Int,
        resourcesCtx: ResourceContext,
        steps: inout [RenderStep]
    ) {
        guard depth <= maxPrecompDepth else { return }

        // PR#32: Merge context for this level
        let resourcesCtxMerged = resourcesCtx.merged(with: targetSceneIR)

        // Build local nodeIndex
        var localNodeIndex: [String: SceneIRNode] = [:]
        for node in targetSceneIR.nodes {
            localNodeIndex[node.id] = node
        }

        // Build matte node IDs
        let matteNodeIds = buildMatteNodeIds(for: targetSceneIR, nodeIndex: localNodeIndex)

        // Iterate renderOrder
        for nodeId in targetSceneIR.renderOrder {
            guard let node = localNodeIndex[nodeId] else { continue }

            let isSkippedMatte = matteNodeIds.contains(nodeId)
            let hasMatte = node.matte != nil
            let hasClip = nodeId.hasPrefix("img_") || nodeId.hasPrefix("pc_")
            let hasMasks = (node.masks?.isEmpty == false)

            let step = RenderStep(
                nodeId: nodeId,
                depth: depth,
                isMatte: hasMatte,
                isSkippedMatte: isSkippedMatte,
                hasClip: hasClip,
                hasMasks: hasMasks
            )
            steps.append(step)

            // PR#32: If this is a precomp node, recurse via ResourceContext
            if node.ty == .precomp,
               let payload = node.payload,
               case .precomp(let pcPayload) = payload,
               let precompResource = resourcesCtxMerged.precomps[pcPayload.ref] {
                buildRenderPlanRecursive(
                    sceneIR: precompResource.sceneIR,
                    depth: depth + 1,
                    resourcesCtx: resourcesCtxMerged,
                    steps: &steps
                )
            }
        }
    }

    // MARK: - PR#31-fixup: Content Local Rect (top-left origin)

    /// Returns the local rect for node content at (0,0) origin.
    ///
    /// PR#31-fixup: Anchor offset is ALREADY applied in computeLocalTransform via T(-a).
    /// Content draws at (0,0) in local space, NOT at (-ax, -ay).
    /// Drawing at (-ax, -ay) would double-count the anchor offset.
    ///
    /// - Parameters:
    ///   - node: The node (unused after fixup, kept for API consistency)
    ///   - size: The content size (from nodeVisualInfo or resource)
    /// - Returns: CGRect at (0,0) with given size
    private func localRectForNodeContent(_ node: SceneIRNode, size: CGSize) -> CGRect {
        return CGRect(x: 0, y: 0, width: size.width, height: size.height)
    }
}
