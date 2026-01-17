//
//  PreviewCanvas.swift
//  DeviceSmokeApp
//
//  Created by PR#16: Static Preview with placeholder rectangles
//

import SwiftUI
import SceneIR

struct PreviewCanvas: View {
    let sceneIR: SceneIR
    let nodeIndex: [String: SceneIRNode]
    let availableSize: CGSize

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
                    for nodeId in sceneIR.renderOrder {
                        guard let node = nodeIndex[nodeId] else { continue }
                        let worldTransform = computeWorldTransform(for: node, cache: &worldTransformCache)
                        drawNode(context: context, node: node, transform: worldTransform)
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

    // MARK: - Drawing

    /// Compute world transform for a node by walking up the parent chain.
    /// Uses cache to avoid recomputing transforms for shared ancestors.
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
            parentWorld = .identity
        }

        // Compute this node's world transform
        let worldTransform = computeLocalTransform(node, parentTransform: parentWorld)

        // Cache and return
        cache[node.id] = worldTransform
        return worldTransform
    }

    private func computeLocalTransform(_ node: SceneIRNode, parentTransform: Mat3) -> Mat3 {
        // Get transform values (with defaults)
        let p = node.tr?.p?.v ?? [0, 0]
        let s = node.tr?.s?.v ?? [1, 1]
        let r = node.tr?.r?.v ?? 0
        let a = node.tr?.a?.v ?? [0, 0]

        let px = CGFloat(p.count > 0 ? p[0] : 0) * canvasScale
        let py = CGFloat(p.count > 1 ? p[1] : 0) * canvasScale
        let sx = CGFloat(s.count > 0 ? s[0] : 1)
        let sy = CGFloat(s.count > 1 ? s[1] : 1)
        let rotation = CGFloat(r)
        let ax = CGFloat(a.count > 0 ? a[0] : 0) * canvasScale
        let ay = CGFloat(a.count > 1 ? a[1] : 0) * canvasScale

        // Build transform: translate(-anchor) -> scale -> rotate -> translate(position)
        // Order: M = parent * T(p) * R(r) * S(s) * T(-a)
        let translateToPosition = Mat3.translate(x: px, y: py)
        let rotate = Mat3.rotate(rotation)
        let scale = Mat3.scale(x: sx, y: sy)
        let translateAnchor = Mat3.translate(x: -ax, y: -ay)

        // Combine: parent * position * rotate * scale * anchor
        return parentTransform * translateToPosition * rotate * scale * translateAnchor
    }

    private func drawNode(context: GraphicsContext, node: SceneIRNode, transform: Mat3) {
        // Determine node size and color based on type
        let (size, color): (CGSize, Color) = nodeVisualInfo(node)

        guard size.width > 0 && size.height > 0 else { return }

        // Create rect centered at origin (anchor is already handled in transform)
        let rect = CGRect(
            x: 0,
            y: 0,
            width: size.width * canvasScale,
            height: size.height * canvasScale
        )

        // Transform the rectangle corners
        let corners = transform.transform(rect: rect)

        // Draw the transformed rectangle as a path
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

        // Draw node id label at center
        let center = CGPoint(
            x: (corners[0].x + corners[2].x) / 2,
            y: (corners[0].y + corners[2].y) / 2
        )

        // Only draw label if node is big enough
        if size.width * canvasScale > 40 && size.height * canvasScale > 20 {
            let text = Text(node.id)
                .font(.system(size: 8))
                .foregroundColor(color)
            context.draw(text, at: center, anchor: .center)
        }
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
            // Default precomp size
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
