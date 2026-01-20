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
//  Updated PR#30-fixup2: Anchor-based localRect for correct mask alignment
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
import SceneIR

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
                    // Build world transform cache
                    var worldTransformCache: [String: Mat3] = [:]

                    // PR#29: Build set of matte node IDs (nodes that serve as matte for the next node)
                    let matteNodeIds = self.buildMatteNodeIds()

                    // Draw in renderOrder (back to front)
                    // PR#24: Apply clipping for MediaBlock content (img_*/pc_* inside mb_*)
                    // PR#29: Handle masks and track mattes
                    // PR#30: Matte must work inside MediaBlock clip path
                    var i = 0
                    while i < sceneIR.renderOrder.count {
                        let nodeId = sceneIR.renderOrder[i]
                        guard let node = nodeIndex[nodeId] else {
                            i += 1
                            continue
                        }

                        // PR#29: Check if this node is a matte for the next node (skip direct drawing)
                        if matteNodeIds.contains(nodeId) {
                            // This is a matte node - it will be drawn as part of the next node's compositing
                            // In debug mode, show the matte overlay
                            if debugMattes {
                                let worldTransform = computeWorldTransform(for: node, cache: &worldTransformCache)
                                drawMatteDebugOverlay(context: context, node: node, transform: worldTransform)
                            }
                            i += 1
                            continue
                        }

                        // PR#30: First determine clipInfo (before checking matte)
                        let clipInfo = getMediaBlockClipInfo(for: node, cache: &worldTransformCache)

                        // PR#30-fixup2: Debug log for mask/anchor verification
                        if debugMasks && nodeId.hasPrefix("pc_") {
                            let masksCount = node.masks?.count ?? 0
                            let anchor = node.tr?.a?.v
                            let (size, _) = nodeVisualInfo(node)
                            print("[PR#30-fixup2] \(nodeId): masks=\(masksCount), anchor=\(anchor ?? []), size=\(size)")
                        }

                        // PR#30: Check if this node has a track matte
                        if let matte = node.matte,
                           let matteNode = nodeIndex[matte.ref] {
                            if let clipInfo = clipInfo {
                                // PR#30-fixup: Matte + MediaBlock clip - combined handling
                                // No matteTransform needed - computed inside using local-to-container
                                drawNodeWithClipAndMatte(
                                    context: context,
                                    contentNode: node,
                                    clipInfo: clipInfo,
                                    matteNode: matteNode,
                                    matteMode: matte.mode,
                                    cache: &worldTransformCache
                                )
                            } else {
                                // PR#29: Matte without clip - use existing method
                                let worldTransform = computeWorldTransform(for: node, cache: &worldTransformCache)
                                let matteTransform = computeWorldTransform(for: matteNode, cache: &worldTransformCache)
                                drawNodeWithMatte(
                                    context: context,
                                    contentNode: node,
                                    contentTransform: worldTransform,
                                    matteNode: matteNode,
                                    matteTransform: matteTransform,
                                    matteMode: matte.mode
                                )
                            }
                            i += 1
                            continue
                        }

                        // No matte - check clip
                        if let clipInfo = clipInfo {
                            // PR#24/PR#30: Draw with slot clipping (now includes masks)
                            drawNodeWithClip(
                                context: context,
                                node: node,
                                clipInfo: clipInfo,
                                cache: &worldTransformCache
                            )
                        } else {
                            // Draw normally (non-MediaBlock content)
                            let worldTransform = computeWorldTransform(for: node, cache: &worldTransformCache)
                            drawNodeWithMasks(context: context, node: node, transform: worldTransform)
                        }
                        i += 1
                    }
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
                    if let maskPath = mask.path.v {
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

            // Build mask path and apply clip
            guard let pathValue = mask.path.v else { continue }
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

    /// PR#24 MUST-1: Check if node is MediaBlock content (img_*/pc_* with mb_* parent).
    /// Returns clip info if clipping is needed, nil otherwise.
    private func getMediaBlockClipInfo(for node: SceneIRNode, cache: inout [String: Mat3]) -> MediaBlockClipInfo? {
        // Check if node id starts with img_ or pc_
        let nodeId = node.id
        guard nodeId.hasPrefix("img_") || nodeId.hasPrefix("pc_") else {
            return nil
        }

        // Check if parent is mb_*
        guard let parentId = node.parent, parentId.hasPrefix("mb_") else {
            return nil
        }

        // Get container node (mb_*)
        guard let containerNode = nodeIndex[parentId] else {
            return nil
        }

        // Get slot dimensions from container's ext
        guard let ext = containerNode.ext,
              let slotWStr = ext["slotW"],
              let slotHStr = ext["slotH"],
              let slotW = Double(slotWStr),
              let slotH = Double(slotHStr),
              slotW > 0, slotH > 0 else {
            return nil
        }

        // PR#24 MUST-2: Get corner radius (best-effort, priority: slotR → cornerRadius → cr)
        let cornerRadius: CGFloat
        if let rStr = ext["slotR"] ?? ext["cornerRadius"] ?? ext["cr"],
           let r = Double(rStr), r > 0 {
            cornerRadius = CGFloat(r)
        } else {
            cornerRadius = 0
        }

        // Compute container world transform
        let containerWorld = computeWorldTransform(for: containerNode, cache: &cache)

        // Compute node's local transform (relative to container, NOT world)
        // PR#24 MUST-3: Use .identity as parent to avoid double parent transform
        let nodeLocal = computeLocalTransform(node, parentTransform: .identity)

        return MediaBlockClipInfo(
            containerWorld: containerWorld,
            nodeLocal: nodeLocal,
            slotW: CGFloat(slotW),
            slotH: CGFloat(slotH),
            cornerRadius: cornerRadius
        )
    }

    /// PR#24: Draw node with slot clipping applied.
    /// Uses container transform for clip rect, then node's local transform for content.
    ///
    /// PR#24-fixup: Placeholder draws slotPath (clipRect), not localRect.
    /// PR#30: Added mask application after nodeLocal transform.
    ///
    /// Transform order (PR#30 spec):
    /// 1. ctx.concatenate(containerWorld)
    /// 2. ctx.clip(to: slotPath) (+ cornerRadius)
    /// 3. ctx.concatenate(nodeLocal)
    /// 4. applyMasks(&ctx, node.masks)
    /// 5. draw content
    private func drawNodeWithClip(
        context: GraphicsContext,
        node: SceneIRNode,
        clipInfo: MediaBlockClipInfo,
        cache: inout [String: Mat3]
    ) {
        // Get node visual info (for color and image size)
        let (size, color) = nodeVisualInfo(node)

        // PR#30: Use drawLayer to isolate clipping and masks
        context.drawLayer { layerContext in
            var ctx = layerContext

            // Step 1: Apply container world transform (enter container space)
            ctx.concatenate(clipInfo.containerWorld.cgAffineTransform)

            // Step 2: Create clip rect centered at container origin
            // mb_* position is at slot center, so clip is centered at (0, 0)
            let clipRect = CGRect(
                x: -clipInfo.slotW / 2,
                y: -clipInfo.slotH / 2,
                width: clipInfo.slotW,
                height: clipInfo.slotH
            )

            // Step 3: Build slot path (with cornerRadius if available)
            // PR#24-fixup MUST-5: cornerRadius best-effort (slotR → cornerRadius → cr)
            let slotPath: Path
            if clipInfo.cornerRadius > 0 {
                slotPath = Path(roundedRect: clipRect, cornerRadius: clipInfo.cornerRadius)
            } else {
                slotPath = Path(clipRect)
            }

            // Step 4: Apply slot clip
            // PR#24-fixup MUST-2: Clip applies to all MediaBlock content
            ctx.clip(to: slotPath)

            // Step 5: Apply node's local transform (relative to container)
            // PR#30: This MUST come before mask application
            ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)

            // Step 6: Apply node masks (PR#30 fix)
            // Masks are defined in node's local coordinates, so apply after nodeLocal transform
            if let masks = node.masks, !masks.isEmpty {
                var debugCtx = layerContext
                debugCtx.concatenate(clipInfo.containerWorld.cgAffineTransform)
                debugCtx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                applyMasks(to: &ctx, masks: masks, debugContext: debugCtx)
            }

            // Step 7: Draw content
            // PR#30-fixup2: Use anchor-based localRect for correct mask alignment
            guard size.width > 0 && size.height > 0 else { return }
            let localRect = localRectForNodeContent(node, size: size)

            if node.ty == .image,
               let payload = node.payload,
               case .image(let img) = payload,
               let cgImage = resolvedImages[img.res] {
                // Draw actual image in anchor-relative coordinates
                let image = Image(decorative: cgImage, scale: 1.0)
                ctx.draw(image, in: localRect)
            } else {
                // Placeholder: show content bounds in anchor-relative local coords
                let rect = Path(localRect)
                ctx.fill(rect, with: .color(color.opacity(0.25)))
                ctx.stroke(rect, with: .color(color), lineWidth: 1)

                // Draw node id label at rect center
                let centerX = localRect.midX
                let centerY = localRect.midY
                let text = Text(node.id)
                    .font(.system(size: 8))
                    .foregroundColor(color)
                ctx.draw(text, at: CGPoint(x: centerX, y: centerY), anchor: .center)
            }
        }

        // PR#30: Debug - draw mask outlines on top (outside clip)
        if debugMasks, let masks = node.masks {
            for mask in masks where mask.op == .add {
                guard let pathValue = mask.path.v else { continue }
                let cgPath = buildCGPath(from: pathValue)
                var ctx = context
                ctx.concatenate(clipInfo.containerWorld.cgAffineTransform)
                ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                ctx.stroke(
                    Path(cgPath),
                    with: .color(.cyan.opacity(0.8)),
                    lineWidth: 1
                )
            }
        }
    }

    // MARK: - Drawing

    /// Compute world transform for a node by walking up the parent chain.
    /// Uses cache to avoid recomputing transforms for shared ancestors.
    ///
    /// PR#23-fixup: canvasScale is applied ONCE at root level (not per-node).
    /// Root-level nodes get `parentWorld = scale(canvasScale)` instead of `.identity`.
    private func computeWorldTransform(for node: SceneIRNode, cache: inout [String: Mat3]) -> Mat3 {
        // Check cache first
        if let cached = cache[node.id] {
            return cached
        }

        // Get parent's world transform (recursively with caching)
        let parentWorld: Mat3
        if let parentId = node.parent, let parentNode = nodeIndex[parentId] {
            parentWorld = computeWorldTransform(for: parentNode, cache: &cache)
        } else {
            // PR#23-fixup MUST-1: Apply canvasScale once at root level.
            // This ensures canvasScale is applied exactly once to the entire scene,
            // avoiding canvasScale^N accumulation in deep hierarchies.
            parentWorld = Mat3.scale(x: canvasScale, y: canvasScale)
        }

        // Compute this node's world transform
        let worldTransform = computeLocalTransform(node, parentTransform: parentWorld)

        // Cache and return
        cache[node.id] = worldTransform
        return worldTransform
    }

    /// PR#23-fixup: Compute local transform in canvas coordinates.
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
        // Get transform values (with defaults)
        let p = node.tr?.p?.v ?? [0, 0]
        let s = node.tr?.s?.v ?? [1, 1]
        let r = node.tr?.r?.v ?? 0
        let a = node.tr?.a?.v ?? [0, 0]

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
        return parentTransform * translateToPosition * rotate * scale * translateAnchor
    }

    private func drawNode(context: GraphicsContext, node: SceneIRNode, transform: Mat3) {
        // PR#28: Handle shape nodes with real path rendering
        if node.ty == .shape {
            drawShape(context: context, node: node, transform: transform)
            return
        }

        // Determine node size and color based on type
        let (size, color): (CGSize, Color) = nodeVisualInfo(node)

        guard size.width > 0 && size.height > 0 else { return }

        // PR#30-fixup2: Use anchor-based localRect for correct mask alignment
        // Local rect in resource pixels, offset by anchor point.
        let localRect = localRectForNodeContent(node, size: size)

        // Transform the rectangle corners (for placeholder and label positioning)
        let corners = transform.transform(rect: localRect)

        // Try to draw image for image nodes
        if node.ty == .image,
           let payload = node.payload,
           case .image(let img) = payload,
           let cgImage = resolvedImages[img.res] {
            // Draw actual image with transform (respects rotation/scale/anchor)
            drawImage(context: context, cgImage: cgImage, transform: transform, localRect: localRect)
        } else {
            // Draw placeholder rectangle
            drawPlaceholder(context: context, corners: corners, color: color)
        }

        // Draw node id label at center
        let center = CGPoint(
            x: (corners[0].x + corners[2].x) / 2,
            y: (corners[0].y + corners[2].y) / 2
        )

        // Only draw label if node is big enough and no image
        // PR#23: size is now scaled through transform, check screen size via corners
        let screenWidth = abs(corners[1].x - corners[0].x)
        let screenHeight = abs(corners[3].y - corners[0].y)
        let hasImage = node.ty == .image && resolvedImages[getImageResId(node)] != nil
        if !hasImage && screenWidth > 40 && screenHeight > 20 {
            let text = Text(node.id)
                .font(.system(size: 8))
                .foregroundColor(color)
            context.draw(text, at: center, anchor: .center)
        }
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

    // MARK: - PR#29/PR#30: Masks

    /// Draw node with masks applied (sequential clip for add operation).
    /// Non-add masks are skipped but shown in debug mode.
    ///
    /// PR#30: Refactored to use applyMasks() helper.
    private func drawNodeWithMasks(context: GraphicsContext, node: SceneIRNode, transform: Mat3) {
        // If no masks, draw normally
        guard let masks = node.masks, !masks.isEmpty else {
            drawNode(context: context, node: node, transform: transform)
            return
        }

        // Use drawLayer to isolate mask clipping
        context.drawLayer { layerContext in
            var ctx = layerContext

            // Apply world transform for mask paths
            ctx.concatenate(transform.cgAffineTransform)

            // PR#30: Use helper to apply masks
            var debugCtx = layerContext
            debugCtx.concatenate(transform.cgAffineTransform)
            applyMasks(to: &ctx, masks: masks, debugContext: debugCtx)

            // Draw node content (already in transformed space)
            drawNodeContent(context: &ctx, node: node)
        }

        // Debug: draw all mask outlines on top (outside clip)
        if debugMasks {
            for mask in masks where mask.op == .add {
                guard let pathValue = mask.path.v else { continue }
                let cgPath = buildCGPath(from: pathValue)
                var ctx = context
                ctx.concatenate(transform.cgAffineTransform)
                ctx.stroke(
                    Path(cgPath),
                    with: .color(.cyan.opacity(0.8)),
                    lineWidth: 1
                )
            }
        }
    }

    /// PR#30: Draw node content in already-transformed context (local coordinates).
    /// Used by drawNodeWithMasks() and drawNodeWithClip() to avoid code duplication.
    private func drawNodeContent(context ctx: inout GraphicsContext, node: SceneIRNode) {
        if node.ty == .shape {
            // Draw shape directly (already in transformed space)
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
        } else {
            // For non-shape nodes (image, precomp, etc.)
            let (size, color) = nodeVisualInfo(node)
            guard size.width > 0 && size.height > 0 else { return }

            // PR#30-fixup2: Use anchor-based localRect for correct mask alignment
            let localRect = localRectForNodeContent(node, size: size)

            if node.ty == .image,
               let payload = node.payload,
               case .image(let img) = payload,
               let cgImage = resolvedImages[img.res] {
                let image = Image(decorative: cgImage, scale: 1.0)
                ctx.draw(image, in: localRect)
            } else {
                // Draw placeholder in anchor-relative local coords
                let rect = Path(localRect)
                ctx.fill(rect, with: .color(color.opacity(0.3)))
                ctx.stroke(rect, with: .color(color), lineWidth: 1)
            }
        }
    }

    // MARK: - PR#29: Track Matte

    /// Draw node with track matte compositing.
    /// Uses drawLayer with destinationIn/destinationOut blend mode.
    private func drawNodeWithMatte(
        context: GraphicsContext,
        contentNode: SceneIRNode,
        contentTransform: Mat3,
        matteNode: SceneIRNode,
        matteTransform: Mat3,
        matteMode: MatteMode
    ) {
        context.drawLayer { layerContext in
            // Step 1: Draw content first (will be masked by matte)
            drawNodeWithMasks(context: layerContext, node: contentNode, transform: contentTransform)

            // Step 2: Draw matte with appropriate blend mode
            var matteCtx = layerContext
            switch matteMode {
            case .alpha:
                matteCtx.blendMode = .destinationIn
            case .inverted:
                matteCtx.blendMode = .destinationOut
            }

            // Draw matte node (its alpha will mask the content)
            drawNode(context: matteCtx, node: matteNode, transform: matteTransform)
        }

        // Debug: show matte outline
        if debugMattes {
            drawMatteDebugOverlay(context: context, node: matteNode, transform: matteTransform)
        }
    }

    /// PR#30-fixup: Draw node with both slot clipping AND track matte compositing.
    /// This handles MediaBlock content that also has a matte.
    ///
    /// Invariant: matte and content must have the same parent (sibling rule).
    /// If not, matte is skipped and content is drawn without it.
    ///
    /// Order (all transforms relative to container, NO world transforms inside):
    /// 1. containerWorld → slot clip
    /// 2. content: contentLocalToContainer → masks → draw
    /// 3. matte: matteLocalToContainer → draw (with destinationIn/out)
    private func drawNodeWithClipAndMatte(
        context: GraphicsContext,
        contentNode: SceneIRNode,
        clipInfo: MediaBlockClipInfo,
        matteNode: SceneIRNode,
        matteMode: MatteMode,
        cache: inout [String: Mat3]
    ) {
        // PR#30-fixup: Runtime guard - matte and content must be siblings (same parent)
        // This is the track matte adjacency invariant from Lottie/SceneIR spec
        if contentNode.parent != matteNode.parent {
            // Invalid hierarchy - skip matte, draw content with clip only
            if debugMattes {
                print("[PR#30] Warning: matte hierarchy invalid - content.parent=\(contentNode.parent ?? "nil") != matte.parent=\(matteNode.parent ?? "nil")")
            }
            drawNodeWithClip(context: context, node: contentNode, clipInfo: clipInfo, cache: &cache)
            return
        }

        // Compute matteLocalToContainer (same way as nodeLocal for content)
        // Both content and matte are relative to the same container (mb_*)
        let matteLocalToContainer = computeLocalTransform(matteNode, parentTransform: .identity)

        // Outer layer: apply slot clip
        context.drawLayer { outerLayer in
            var clippedCtx = outerLayer

            // Step 1: Apply container world transform
            clippedCtx.concatenate(clipInfo.containerWorld.cgAffineTransform)

            // Step 2: Build and apply slot clip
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

            // Inner layer: matte compositing (inside the slot clip)
            clippedCtx.drawLayer { matteLayer in
                // Step 3: Draw content with contentLocalToContainer transform and masks
                var contentCtx = matteLayer
                contentCtx.concatenate(clipInfo.nodeLocal.cgAffineTransform)

                // Apply masks if present
                if let masks = contentNode.masks, !masks.isEmpty {
                    var debugCtx = matteLayer
                    debugCtx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                    applyMasks(to: &contentCtx, masks: masks, debugContext: debugCtx)
                }

                // Draw content
                drawNodeContent(context: &contentCtx, node: contentNode)

                // Step 4: Draw matte with matteLocalToContainer transform and blend mode
                var matteCtx = matteLayer
                switch matteMode {
                case .alpha:
                    matteCtx.blendMode = .destinationIn
                case .inverted:
                    matteCtx.blendMode = .destinationOut
                }

                // Apply matte's local transform (relative to container, NOT world)
                matteCtx.concatenate(matteLocalToContainer.cgAffineTransform)

                // Draw matte node content
                drawNodeContent(context: &matteCtx, node: matteNode)
            }
        }

        // Debug: show matte outline (using world transform for debug overlay)
        if debugMattes {
            let matteWorldTransform = computeWorldTransform(for: matteNode, cache: &cache)
            drawMatteDebugOverlay(context: context, node: matteNode, transform: matteWorldTransform)
        }

        // Debug: show mask outlines
        if debugMasks, let masks = contentNode.masks {
            for mask in masks where mask.op == .add {
                guard let pathValue = mask.path.v else { continue }
                let cgPath = buildCGPath(from: pathValue)
                var ctx = context
                ctx.concatenate(clipInfo.containerWorld.cgAffineTransform)
                ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)
                ctx.stroke(
                    Path(cgPath),
                    with: .color(.cyan.opacity(0.8)),
                    lineWidth: 1
                )
            }
        }
    }

    /// Draw debug overlay for matte node (semi-transparent fill + outline).
    private func drawMatteDebugOverlay(context: GraphicsContext, node: SceneIRNode, transform: Mat3) {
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
            // Non-shape matte: draw bounding box
            let (size, _) = nodeVisualInfo(node)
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

    private func nodeVisualInfo(_ node: SceneIRNode) -> (size: CGSize, color: Color) {
        switch node.ty {
        case .image:
            // Get size from resources if available
            if let payload = node.payload,
               case .image(let img) = payload,
               let images = sceneIR.resources?.images,
               let resource = images[img.res] {
                return (CGSize(width: CGFloat(resource.w), height: CGFloat(resource.h)), .blue)
            }
            return (CGSize(width: 100, height: 100), .blue)

        case .precomp:
            // PR#17: Get size from precomp resource's nested canvas
            if let payload = node.payload,
               case .precomp(let pc) = payload,
               let precomps = sceneIR.resources?.precomps,
               let precompResource = precomps[pc.ref] {
                let w = precompResource.sceneIR.canvas.width
                let h = precompResource.sceneIR.canvas.height
                return (CGSize(width: CGFloat(w), height: CGFloat(h)), .purple)
            }
            // Fallback: 100x100
            return (CGSize(width: 100, height: 100), .purple)

        case .shape:
            // Default shape size
            return (CGSize(width: 50, height: 50), .orange)

        case .group, .null:
            // Don't draw groups/nulls
            return (.zero, .clear)
        }
    }

    // MARK: - PR#30-fixup2: Anchor-based Local Rect

    /// Returns the local rect for node content, offset by anchor point.
    /// In Lottie/AE, local coordinate (0,0) = anchor point.
    /// So content rect is CGRect(x: -ax, y: -ay, width: w, height: h).
    ///
    /// - Parameters:
    ///   - node: The node to get anchor from
    ///   - size: The content size (from nodeVisualInfo or resource)
    /// - Returns: CGRect offset by anchor, or centered if no anchor specified
    private func localRectForNodeContent(_ node: SceneIRNode, size: CGSize) -> CGRect {
        let w = size.width
        let h = size.height
        // Get anchor from node transform, fallback to center
        let ax = CGFloat(node.tr?.a?.v?[safe: 0] ?? Float(w / 2))
        let ay = CGFloat(node.tr?.a?.v?[safe: 1] ?? Float(h / 2))
        return CGRect(x: -ax, y: -ay, width: w, height: h)
    }
}
