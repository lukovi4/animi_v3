import Foundation

/// Canonicalizer for SceneIR - ensures deterministic output.
/// Based on SceneIR Specification v1.0, Section 1.4.
public enum SceneIRCanonicalizer {

    /// Canonicalizes a SceneIR for deterministic serialization.
    /// - Parameter sceneIR: The SceneIR to canonicalize.
    /// - Returns: Canonicalized SceneIR.
    ///
    /// Rules:
    /// 1. nodes sorted by id (lexicographically)
    /// 2. renderOrder: if empty, generate from nodes sorted by id; otherwise preserve as-is
    /// 3. keyframes sorted by frame
    public static func canonicalize(_ sceneIR: SceneIR) -> SceneIR {
        var result = sceneIR

        // 1. Sort nodes by id
        result.nodes = sceneIR.nodes.sorted { $0.id < $1.id }

        // 2. Canonicalize keyframes within each node
        result.nodes = result.nodes.map { canonicalizeNode($0) }

        // 3. Generate renderOrder if empty, otherwise preserve
        if sceneIR.renderOrder.isEmpty {
            result.renderOrder = result.nodes.map { $0.id }
        }
        // If renderOrder is not empty, we preserve it as-is (per tech lead requirement)

        return result
    }

    // MARK: - Node Canonicalization

    private static func canonicalizeNode(_ node: SceneIRNode) -> SceneIRNode {
        let canonicalizedTr = node.tr.map { canonicalizeTransform($0) }
        let canonicalizedPayload = node.payload.map { canonicalizePayload($0) }
        let canonicalizedMasks = node.masks.map { canonicalizeMasks($0) }

        return SceneIRNode(
            id: node.id,
            ty: node.ty,
            parent: node.parent,
            name: node.name,
            tr: canonicalizedTr,
            in: node.in,
            out: node.out,
            start: node.start,
            payload: canonicalizedPayload,
            masks: canonicalizedMasks,
            matte: node.matte,
            ext: node.ext
        )
    }

    // MARK: - Masks Canonicalization

    private static func canonicalizeMasks(_ masks: [Mask]) -> [Mask] {
        masks.map { mask in
            Mask(
                op: mask.op,
                path: canonicalizeTrackPath(mask.path),
                inv: mask.inv
            )
        }
    }

    // MARK: - Payload Canonicalization

    private static func canonicalizePayload(_ payload: NodePayload) -> NodePayload {
        switch payload {
        case .image:
            // Image payload has no tracks to canonicalize
            return payload

        case .precomp:
            // Precomp payload has no tracks to canonicalize
            return payload

        case .shape(let shapePayload):
            // Canonicalize path (TrackPath), fill.color (TrackColor) and fill.opacity (TrackFloat)
            let canonicalizedPath = shapePayload.path.map { canonicalizeTrackPath($0) }
            let canonicalizedFill = shapePayload.fill.map { canonicalizeFillSpec($0) }
            return .shape(ShapePayload(path: canonicalizedPath, fill: canonicalizedFill))
        }
    }

    private static func canonicalizeFillSpec(_ fill: FillSpec) -> FillSpec {
        FillSpec(
            color: canonicalizeTrackColor(fill.color),
            opacity: fill.opacity.map { canonicalizeTrackFloat($0) }
        )
    }

    private static func canonicalizeTransform(_ tr: NodeTransform) -> NodeTransform {
        NodeTransform(
            p: tr.p.map { canonicalizeTrackVec2($0) },
            r: tr.r.map { canonicalizeTrackFloat($0) },
            s: tr.s.map { canonicalizeTrackVec2($0) },
            a: tr.a.map { canonicalizeTrackVec2($0) },
            o: tr.o.map { canonicalizeTrackFloat($0) }
        )
    }

    // MARK: - Track Canonicalization (sort keyframes by frame)

    private static func canonicalizeTrackFloat(_ track: TrackFloat) -> TrackFloat {
        guard let keyframes = track.k, !keyframes.isEmpty else {
            return track
        }

        var result = track
        result.k = keyframes.sorted { $0.f < $1.f }
        return result
    }

    private static func canonicalizeTrackVec2(_ track: TrackVec2) -> TrackVec2 {
        guard let keyframes = track.k, !keyframes.isEmpty else {
            return track
        }

        var result = track
        result.k = keyframes.sorted { $0.f < $1.f }
        return result
    }

    private static func canonicalizeTrackColor(_ track: TrackColor) -> TrackColor {
        guard let keyframes = track.k, !keyframes.isEmpty else {
            return track
        }

        var result = track
        result.k = keyframes.sorted { $0.f < $1.f }
        return result
    }

    private static func canonicalizeTrackPath(_ track: TrackPath) -> TrackPath {
        guard let keyframes = track.k, !keyframes.isEmpty else {
            return track
        }

        var result = track
        result.k = keyframes.sorted { $0.f < $1.f }
        return result
    }
}
