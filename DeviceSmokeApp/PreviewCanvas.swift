//
//  PreviewCanvas.swift
//  DeviceSmokeApp
//
//  Created by PR#16: Static Preview with placeholder rectangles
//  Updated PR#17: Load real images + correct precomp sizes
//  Updated PR#23-fixup: canvasScale at root level only (no per-node canvasScale)
//  Updated PR#24: Clip MediaBlock content by slotRect (+ cornerRadius best-effort)
//  Updated PR#28: Real shape path rendering (rectangle/ellipse/bezier)
//

import SwiftUI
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

                    // Draw in renderOrder (back to front)
                    // PR#24: Apply clipping for MediaBlock content (img_*/pc_* inside mb_*)
                    for nodeId in sceneIR.renderOrder {
                        guard let node = nodeIndex[nodeId] else {
                            continue
                        }

                        // PR#24: Check if this is MediaBlock content that needs clipping
                        if let clipInfo = getMediaBlockClipInfo(for: node, cache: &worldTransformCache) {
                            // Draw with slot clipping
                            drawNodeWithClip(
                                context: context,
                                node: node,
                                clipInfo: clipInfo,
                                cache: &worldTransformCache
                            )
                        } else {
                            // Draw normally (non-MediaBlock content)
                            let worldTransform = computeWorldTransform(for: node, cache: &worldTransformCache)
                            drawNode(context: context, node: node, transform: worldTransform)
                        }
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
    private func drawNodeWithClip(
        context: GraphicsContext,
        node: SceneIRNode,
        clipInfo: MediaBlockClipInfo,
        cache: inout [String: Mat3]
    ) {
        // Get node visual info (for color and image size)
        let (size, color) = nodeVisualInfo(node)

        // Create clipped context
        var ctx = context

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

        // Step 4: Apply clip — active for both placeholder and image
        // PR#24-fixup MUST-2: Clip applies to all MediaBlock content
        ctx.clip(to: slotPath)

        // Step 5: Draw content
        if node.ty == .image,
           let payload = node.payload,
           case .image(let img) = payload,
           let cgImage = resolvedImages[img.res] {
            // PR#24-fixup MUST-3: Image uses containerWorld + nodeLocal
            // Apply node's local transform (relative to container)
            ctx.concatenate(clipInfo.nodeLocal.cgAffineTransform)

            // Draw actual image in resource pixels
            guard size.width > 0 && size.height > 0 else { return }
            let localRect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
            let image = Image(decorative: cgImage, scale: 1.0)
            ctx.draw(image, in: localRect)
        } else {
            // PR#24-fixup MUST-1: Placeholder draws slotPath, NOT localRect
            // Placeholder shows the SLOT bounds, not the content
            // No nodeLocal transform — we're already in container space
            ctx.fill(slotPath, with: .color(color.opacity(0.25)))
            ctx.stroke(slotPath, with: .color(color), lineWidth: 1)

            // Draw node id label at center of slot
            let text = Text(node.id)
                .font(.system(size: 8))
                .foregroundColor(color)
            ctx.draw(text, at: CGPoint(x: 0, y: 0), anchor: .center)
        }

        // Note: SwiftUI Canvas automatically restores state after closure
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

        // PR#23: Local rect in resource pixels (no canvasScale here).
        // The transform matrix already includes canvasScale in S component.
        let localRect = CGRect(
            x: 0,
            y: 0,
            width: size.width,
            height: size.height
        )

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

            // Check if tangents are zero (straight line)
            let isStraight = (outTangent[safe: 0] ?? 0) == 0 &&
                             (outTangent[safe: 1] ?? 0) == 0 &&
                             (inTangent[safe: 0] ?? 0) == 0 &&
                             (inTangent[safe: 1] ?? 0) == 0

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

            let isStraight = (outTangent[safe: 0] ?? 0) == 0 &&
                             (outTangent[safe: 1] ?? 0) == 0 &&
                             (inTangent[safe: 0] ?? 0) == 0 &&
                             (inTangent[safe: 1] ?? 0) == 0

            if isStraight {
                path.closeSubpath()
            } else {
                path.addCurve(to: firstPoint, control1: cp1, control2: cp2)
                path.closeSubpath()
            }
        }

        return path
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
}
