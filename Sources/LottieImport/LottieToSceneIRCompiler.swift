import Foundation
import CoreTypes
import SceneIR

/// Compiles Lottie animation to SceneIR.
/// Based on Lottie Import Specification v1.0.
///
/// ## Error Categories Contract (PR#10.1 D1)
///
/// This compiler may return the following error categories:
/// - `ANIMATION_INVALID`: Invalid mask path format, missing vertices
/// - `LOTTIE_UNSUPPORTED`: Animated mask paths (not supported in v1)
///
/// See `LottieValidator` for the complete error categories contract.
public enum LottieToSceneIRCompiler {

    // MARK: - Public API

    /// Compiles a Lottie animation to SceneIR.
    /// - Parameters:
    ///   - animation: The validated Lottie animation.
    ///   - resources: Optional image resources resolver.
    /// - Returns: `.success(SceneIR)` or `.failure(ImportError)`.
    public static func compile(_ animation: LottieAnimation) -> Result<SceneIR, ImportError> {
        // Build canvas
        let canvas = buildCanvas(animation)

        // Build nodes from layers
        var nodes: [SceneIRNode] = []

        // Process layers in reverse order to match visual stacking.
        // Per Lottie specification: layers[0] is visually on top.
        // Per SceneIR Spec v1 Section 4.2 (renderOrder): first element renders first (back), last element renders last (front).
        // Therefore: Lottie layers must be reversed so that layer[0] ends up last in renderOrder (front).
        let reversedLayers = Array(animation.layers.reversed())

        for layer in reversedLayers {
            guard layer.ind != nil else {
                return .failure(.animationInvalid(
                    message: "lottie: layer.ind is required"
                ))
            }

            // Compile layer to node
            switch compileLayer(layer, animation: animation) {
            case .success(let node):
                nodes.append(node)
            case .failure(let error):
                return .failure(error)
            }
        }

        // Build renderOrder with matte adjacency guarantee (PR#10-fix blocker 3)
        let renderOrder = buildRenderOrder(layers: reversedLayers, animation: animation)

        // Build resources
        let resources = buildResources(animation)

        // Create SceneIR
        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: canvas,
            nodes: nodes,
            renderOrder: renderOrder,
            resources: resources
        )

        // Canonicalize
        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        return .success(canonicalized)
    }

    // MARK: - Canvas

    private static func buildCanvas(_ animation: LottieAnimation) -> SceneIRCanvas {
        let fps = Int(animation.fr) // Already validated to be integer
        let frameCount = Int(animation.op - animation.ip)

        return SceneIRCanvas(
            width: animation.w,
            height: animation.h,
            fps: fps,
            frameCount: frameCount
        )
    }

    // MARK: - Layer Compilation

    private static func compileLayer(_ layer: LottieLayer, animation: LottieAnimation) -> Result<SceneIRNode, ImportError> {
        guard let ind = layer.ind else {
            return .failure(.animationInvalid(message: "lottie: layer.ind is required"))
        }

        let nodeId = "l_\(ind)"

        // Build parent reference (PR#10 critical correction #3)
        let parentId: String?
        if let parent = layer.parent {
            parentId = "l_\(parent)"
        } else {
            parentId = nil
        }

        // Build timing
        // PR#10-fix blocker 4: start = layer.st - animation.ip, nil if st is absent (not 0)
        // Per SceneIR spec: start is optional
        let start: Int?
        if let st = layer.st {
            start = Int(st - animation.ip)
        } else {
            start = nil
        }

        // PR#15: Clamp layer out to frameCount
        // Lottie allows layer.op > composition.op, meaning "show until end of timeline"
        // SceneIR requires out <= frameCount, so we clamp it
        let frameCount = Int(animation.op - animation.ip)
        let inFrame = Int(layer.ip - animation.ip)
        let rawOut = Int(layer.op - animation.ip)
        let outFrame = min(max(rawOut, 0), frameCount)

        // PR#15: Check for non-positive duration after clamp
        if outFrame <= inFrame {
            return .failure(.animationInvalid(
                message: "lottie: layer '\(nodeId)' has non-positive duration after out clamp (in=\(inFrame), out=\(outFrame), frameCount=\(frameCount))"
            ))
        }

        // Build transform
        let transform: NodeTransform?
        switch buildTransform(layer.ks) {
        case .success(let t):
            transform = t
        case .failure(let error):
            return .failure(error)
        }

        // Build masks
        let masks: [Mask]?
        switch buildMasks(layer.masksProperties, ip: animation.ip, frameCount: frameCount) {
        case .success(let m):
            masks = m
        case .failure(let error):
            return .failure(error)
        }

        // Build matte
        let matte = buildMatte(layer, animation: animation)

        // Build payload and determine type
        let nodeType: NodeType
        let payload: NodePayload?
        switch buildPayload(layer) {
        case .success(let (type, p)):
            nodeType = type
            payload = p
        case .failure(let error):
            return .failure(error)
        }

        // PR#18: time is required for precomp nodes (constant 0.0 in v1)
        let time: TrackFloat? = (nodeType == .precomp) ? TrackFloat.constant(0.0) : nil

        let node = SceneIRNode(
            id: nodeId,
            ty: nodeType,
            parent: parentId,
            name: layer.nm,
            tr: transform,
            in: inFrame,
            out: outFrame,
            start: start,
            payload: payload,
            masks: masks,
            matte: matte,
            ext: nil,
            time: time
        )

        return .success(node)
    }

    // MARK: - Transform

    private static func buildTransform(_ lottieTransform: LottieTransform?) -> Result<NodeTransform?, ImportError> {
        guard let ks = lottieTransform else { return .success(nil) }

        let position: TrackVec2?
        switch buildTrackVec2(ks.p) {
        case .success(let p): position = p
        case .failure(let error): return .failure(error)
        }

        let scale: TrackVec2?
        switch buildScaleTrack(ks.s) {
        case .success(let s): scale = s
        case .failure(let error): return .failure(error)
        }

        let rotation = buildRotationTrack(ks.r)

        let anchor: TrackVec2?
        switch buildTrackVec2(ks.a) {
        case .success(let a): anchor = a
        case .failure(let error): return .failure(error)
        }

        let opacity = buildOpacityTrack(ks.o)

        // Return nil if all components are nil
        if position == nil && scale == nil && rotation == nil && anchor == nil && opacity == nil {
            return .success(nil)
        }

        return .success(NodeTransform(
            p: position,
            r: rotation,
            s: scale,
            a: anchor,
            o: opacity
        ))
    }

    private static func buildTrackVec2(_ property: LottieAnimatedProperty?) -> Result<TrackVec2?, ImportError> {
        guard let prop = property, let value = prop.k else { return .success(nil) }

        if prop.isAnimated {
            // Animated property
            guard case .keyframes(let keyframes) = value else { return .success(nil) }
            var sceneKeyframes: [KeyframeVec2] = []
            for kf in keyframes {
                switch buildKeyframeVec2(kf) {
                case .success(let keyframe):
                    if let keyframe = keyframe {
                        sceneKeyframes.append(keyframe)
                    }
                case .failure(let error):
                    return .failure(error)
                }
            }
            // PR#11-fix: return nil if no valid keyframes collected
            if sceneKeyframes.isEmpty {
                return .success(nil)
            }
            return .success(TrackVec2(t: "vec2", v: nil, k: sceneKeyframes))
        } else {
            // Constant property
            switch value {
            case .array(let arr):
                switch normalizeVec2(arr) {
                case .success(let normalized):
                    return .success(TrackVec2.constant(normalized))
                case .failure(let error):
                    return .failure(error)
                }
            case .number(let num):
                return .success(TrackVec2.constant([num, num]))
            case .keyframes(let keyframes):
                // Single keyframe = constant
                if let first = keyframes.first, let s = first.s?.asArray {
                    switch normalizeVec2(s) {
                    case .success(let normalized):
                        return .success(TrackVec2.constant(normalized))
                    case .failure(let error):
                        return .failure(error)
                    }
                }
                return .success(nil)
            case .shape:
                return .success(nil)
            }
        }
    }

    private static func buildScaleTrack(_ property: LottieAnimatedProperty?) -> Result<TrackVec2?, ImportError> {
        guard let prop = property, let value = prop.k else { return .success(nil) }

        // Scale in Lottie is in percent (100 = 1.0)
        // PR#11: First normalize to vec2, then convert percent
        let convertScale: ([Float]) -> [Float] = { arr in
            arr.map { $0 / 100.0 }
        }

        if prop.isAnimated {
            guard case .keyframes(let keyframes) = value else { return .success(nil) }
            var sceneKeyframes: [KeyframeVec2] = []
            for kf in keyframes {
                guard let frame = kf.t, let s = kf.s?.asArray else { continue }
                switch normalizeVec2(s) {
                case .success(let normalized):
                    let easing = buildEasing(kf.i, kf.o)
                    sceneKeyframes.append(KeyframeVec2(
                        f: Int(frame),
                        v: convertScale(normalized),
                        h: kf.h == 1 ? true : nil,
                        e: easing
                    ))
                case .failure(let error):
                    return .failure(error)
                }
            }
            // PR#11-fix: return nil if no valid keyframes collected
            if sceneKeyframes.isEmpty {
                return .success(nil)
            }
            return .success(TrackVec2(t: "vec2", v: nil, k: sceneKeyframes))
        } else {
            switch value {
            case .array(let arr):
                switch normalizeVec2(arr) {
                case .success(let normalized):
                    return .success(TrackVec2.constant(convertScale(normalized)))
                case .failure(let error):
                    return .failure(error)
                }
            case .number(let num):
                let scaled = num / 100.0
                return .success(TrackVec2.constant([scaled, scaled]))
            case .keyframes(let keyframes):
                if let first = keyframes.first, let s = first.s?.asArray {
                    switch normalizeVec2(s) {
                    case .success(let normalized):
                        return .success(TrackVec2.constant(convertScale(normalized)))
                    case .failure(let error):
                        return .failure(error)
                    }
                }
                return .success(nil)
            case .shape:
                return .success(nil)
            }
        }
    }

    private static func buildRotationTrack(_ property: LottieAnimatedProperty?) -> TrackFloat? {
        guard let prop = property, let value = prop.k else { return nil }

        // Rotation in Lottie is degrees, SceneIR is radians
        let degreesToRadians: (Float) -> Float = { $0 * .pi / 180.0 }

        if prop.isAnimated {
            guard case .keyframes(let keyframes) = value else { return nil }
            let sceneKeyframes: [KeyframeFloat] = keyframes.compactMap { kf in
                guard let frame = kf.t, let s = kf.s?.asArray, let deg = s.first else { return nil }
                let easing = buildEasing(kf.i, kf.o)
                return KeyframeFloat(
                    f: Int(frame),
                    v: degreesToRadians(deg),
                    h: kf.h == 1 ? true : nil,
                    e: easing
                )
            }
            return TrackFloat(t: "float", v: nil, k: sceneKeyframes)
        } else {
            switch value {
            case .number(let num):
                return TrackFloat.constant(degreesToRadians(num))
            case .array(let arr):
                if let deg = arr.first {
                    return TrackFloat.constant(degreesToRadians(deg))
                }
                return nil
            case .keyframes(let keyframes):
                if let first = keyframes.first, let s = first.s?.asArray, let deg = s.first {
                    return TrackFloat.constant(degreesToRadians(deg))
                }
                return nil
            case .shape:
                return nil
            }
        }
    }

    private static func buildOpacityTrack(_ property: LottieAnimatedProperty?) -> TrackFloat? {
        guard let prop = property, let value = prop.k else { return nil }

        // Opacity in Lottie is 0-100, SceneIR is 0-1
        let convertOpacity: (Float) -> Float = { $0 / 100.0 }

        if prop.isAnimated {
            guard case .keyframes(let keyframes) = value else { return nil }
            let sceneKeyframes: [KeyframeFloat] = keyframes.compactMap { kf in
                guard let frame = kf.t, let s = kf.s?.asArray, let op = s.first else { return nil }
                let easing = buildEasing(kf.i, kf.o)
                return KeyframeFloat(
                    f: Int(frame),
                    v: convertOpacity(op),
                    h: kf.h == 1 ? true : nil,
                    e: easing
                )
            }
            return TrackFloat(t: "float", v: nil, k: sceneKeyframes)
        } else {
            switch value {
            case .number(let num):
                return TrackFloat.constant(convertOpacity(num))
            case .array(let arr):
                if let op = arr.first {
                    return TrackFloat.constant(convertOpacity(op))
                }
                return nil
            case .keyframes(let keyframes):
                if let first = keyframes.first, let s = first.s?.asArray, let op = s.first {
                    return TrackFloat.constant(convertOpacity(op))
                }
                return nil
            case .shape:
                return nil
            }
        }
    }

    private static func buildKeyframeVec2(_ kf: LottieKeyframe) -> Result<KeyframeVec2?, ImportError> {
        guard let frame = kf.t, let s = kf.s?.asArray else { return .success(nil) }

        switch normalizeVec2(s) {
        case .success(let normalized):
            let easing = buildEasing(kf.i, kf.o)
            return .success(KeyframeVec2(
                f: Int(frame),
                v: normalized,
                h: kf.h == 1 ? true : nil,
                e: easing
            ))
        case .failure(let error):
            return .failure(error)
        }
    }

    private static func buildEasing(_ inHandle: LottieBezierHandle?, _ outHandle: LottieBezierHandle?) -> Easing? {
        guard let inH = inHandle, let outH = outHandle else { return nil }

        let inX = extractHandleValue(inH.x) ?? [0]
        let inY = extractHandleValue(inH.y) ?? [0]
        let outX = extractHandleValue(outH.x) ?? [1]
        let outY = extractHandleValue(outH.y) ?? [1]

        // Clamp bezier handles to [0, 1]
        let clampedIn = [min(max(inX.first ?? 0, 0), 1), min(max(inY.first ?? 0, 0), 1)]
        let clampedOut = [min(max(outX.first ?? 1, 0), 1), min(max(outY.first ?? 1, 0), 1)]

        return Easing(in: clampedIn, out: clampedOut)
    }

    private static func extractHandleValue(_ value: LottieHandleValue?) -> [Float]? {
        guard let v = value else { return nil }
        switch v {
        case .single(let f):
            return [f]
        case .array(let arr):
            return arr
        }
    }

    // MARK: - Masks

    private static func buildMasks(_ lottieMasks: [LottieMask]?, ip: Float, frameCount: Int) -> Result<[Mask]?, ImportError> {
        guard let masks = lottieMasks, !masks.isEmpty else { return .success(nil) }

        var result: [Mask] = []
        for mask in masks {
            switch buildMaskPath(mask.pt, ip: ip, frameCount: frameCount) {
            case .success(let path):
                guard let path = path else { continue }

                let op: MaskOperation
                switch mask.mode {
                case "a": op = .add
                case "s": op = .subtract
                case "i": op = .intersect
                default: op = .add
                }

                result.append(Mask(op: op, path: path, inv: mask.inv))
            case .failure(let error):
                return .failure(error)
            }
        }

        return .success(result.isEmpty ? nil : result)
    }

    private static func buildMaskPath(_ property: LottieAnimatedProperty?, ip: Float, frameCount: Int) -> Result<TrackPath?, ImportError> {
        guard let prop = property, let value = prop.k else { return .success(nil) }

        // PR#18: Support animated mask paths
        if prop.isAnimated {
            guard case .keyframes(let keyframes) = value else {
                return .failure(.animationInvalid(
                    message: "lottie: animated mask path has no keyframes"
                ))
            }

            // Collect path keyframes
            var sceneKeyframes: [KeyframePath] = []
            var referenceVertexCount: Int?

            for (index, kf) in keyframes.enumerated() {
                // PR#18-fixup: Missing shape data is an error, not skippable
                guard let shapeData = kf.s?.asShape else {
                    return .failure(.animationInvalid(
                        message: "lottie: animated mask path keyframe \(index) missing shape data"
                    ))
                }

                guard let vertices = shapeData.v, !vertices.isEmpty else {
                    return .failure(.animationInvalid(
                        message: "lottie: mask path keyframe has no vertices"
                    ))
                }

                // PR#18: Validate morph topology - all keyframes must have same vertex count
                if let refCount = referenceVertexCount {
                    if vertices.count != refCount {
                        return .failure(.lottieUnsupported(
                            message: "lottie: animated mask path morph topology mismatch (kf 0 has \(refCount) pts, kf \(index) has \(vertices.count) pts)"
                        ))
                    }
                } else {
                    referenceVertexCount = vertices.count
                }

                // PR#18-fixup: Validate i/o tangent counts if present
                if let inTangents = shapeData.i, inTangents.count != vertices.count {
                    return .failure(.lottieUnsupported(
                        message: "lottie: mask path topology mismatch: i.count (\(inTangents.count)) != v.count (\(vertices.count))"
                    ))
                }
                if let outTangents = shapeData.o, outTangents.count != vertices.count {
                    return .failure(.lottieUnsupported(
                        message: "lottie: mask path topology mismatch: o.count (\(outTangents.count)) != v.count (\(vertices.count))"
                    ))
                }

                let pathValue = PathValue(
                    c: shapeData.c ?? false,
                    p: vertices,
                    i: shapeData.i ?? vertices.map { _ in [0.0, 0.0] },
                    o: shapeData.o ?? vertices.map { _ in [0.0, 0.0] }
                )

                // PR#19: Convert frame from Lottie timeline to scene timeline with clamp to [0, frameCount]
                let raw = Int((kf.t ?? 0) - ip)
                let frame = min(max(raw, 0), frameCount)
                let easing = buildEasing(kf.i, kf.o)
                let hold = kf.h == 1 ? true : nil

                sceneKeyframes.append(KeyframePath(f: frame, v: pathValue, h: hold, e: easing))
            }

            if sceneKeyframes.isEmpty {
                return .failure(.animationInvalid(
                    message: "lottie: animated mask path has no valid keyframes"
                ))
            }

            // PR#19: Dedup - if multiple keyframes map to same frame after clamp, last wins
            var dedupDict: [Int: KeyframePath] = [:]
            for kf in sceneKeyframes {
                dedupDict[kf.f] = kf  // overwrite = last wins
            }
            let sortedUnique = dedupDict.values.sorted { $0.f < $1.f }

            return .success(TrackPath(t: "path", v: nil, k: sortedUnique))
        }

        // Constant path - parse shape data
        switch value {
        case .shape(let shapeData):
            // Convert Lottie shape data to SceneIR PathValue
            guard let vertices = shapeData.v, !vertices.isEmpty else {
                return .failure(.animationInvalid(
                    message: "lottie: mask path has no vertices"
                ))
            }

            let pathValue = PathValue(
                c: shapeData.c ?? false,
                p: vertices,
                i: shapeData.i ?? vertices.map { _ in [0.0, 0.0] },
                o: shapeData.o ?? vertices.map { _ in [0.0, 0.0] }
            )
            return .success(TrackPath(t: "path", v: pathValue, k: nil))

        case .keyframes(let keyframes):
            // Non-animated but has keyframes format - treat as single keyframe constant
            if let first = keyframes.first, let shapeData = first.s?.asShape {
                guard let vertices = shapeData.v, !vertices.isEmpty else {
                    return .failure(.animationInvalid(
                        message: "lottie: mask path has no vertices"
                    ))
                }

                let pathValue = PathValue(
                    c: shapeData.c ?? false,
                    p: vertices,
                    i: shapeData.i ?? vertices.map { _ in [0.0, 0.0] },
                    o: shapeData.o ?? vertices.map { _ in [0.0, 0.0] }
                )
                return .success(TrackPath(t: "path", v: pathValue, k: nil))
            }
            return .failure(.animationInvalid(
                message: "lottie: invalid mask path keyframe format"
            ))

        default:
            // Number or array - invalid for path
            return .failure(.animationInvalid(
                message: "lottie: invalid mask path format"
            ))
        }
    }

    // MARK: - Matte

    private static func buildMatte(_ layer: LottieLayer, animation: LottieAnimation) -> TrackMatte? {
        guard let tt = layer.tt, tt != 0 else { return nil }

        let mode: MatteMode
        switch tt {
        case 1: mode = .alpha
        case 2: mode = .inverted
        default: mode = .alpha
        }

        // Find matte layer (layer above in Lottie order)
        guard let layerIndex = animation.layers.firstIndex(where: { $0.ind == layer.ind }),
              layerIndex > 0 else {
            return nil
        }

        let matteLayer = animation.layers[layerIndex - 1]
        guard let matteInd = matteLayer.ind else { return nil }

        return TrackMatte(mode: mode, ref: "l_\(matteInd)")
    }

    // MARK: - Payload

    private static func buildPayload(_ layer: LottieLayer) -> Result<(NodeType, NodePayload?), ImportError> {
        switch layer.ty {
        case .null:
            return .success((.null, nil))

        case .image:
            if let refId = layer.refId {
                return .success((.image, .image(ImagePayload(res: refId))))
            }
            return .success((.null, nil))

        case .precomp:
            if let refId = layer.refId {
                return .success((.precomp, .precomp(PrecompPayload(ref: refId))))
            }
            return .success((.null, nil))

        case .shape:
            // Build shape from shapes array
            if let shapes = layer.shapes {
                switch extractShapeData(shapes) {
                case .success(let (path, fill)):
                    if path != nil || fill != nil {
                        return .success((.shape, .shape(ShapePayload(path: path, fill: fill))))
                    }
                case .failure(let error):
                    return .failure(error)
                }
            }
            return .success((.shape, nil))

        default:
            return .success((.null, nil))
        }
    }

    private static func extractShapeData(_ shapes: [LottieShapeItem]) -> Result<(TrackPath?, FillSpec?), ImportError> {
        var path: TrackPath?
        var fill: FillSpec?
        var encounteredError: ImportError?

        func processItems(_ items: [LottieShapeItem]) {
            for item in items {
                // Stop processing if we hit an error
                if encounteredError != nil { return }

                switch item.ty {
                case .group:
                    if let nested = item.it {
                        processItems(nested)
                    }
                case .shape:
                    if let ks = item.ks {
                        switch buildShapePath(ks) {
                        case .success(let p):
                            path = p
                        case .failure(let error):
                            encounteredError = error
                            return
                        }
                    }
                case .rect:
                    // Convert rect to path
                    path = buildRectPath(item)
                case .ellipse:
                    // PR#28: Convert ellipse to bezier path
                    path = buildEllipsePath(item)
                case .fill:
                    fill = buildFillSpec(item)
                default:
                    break
                }
            }
        }

        processItems(shapes)

        if let error = encounteredError {
            return .failure(error)
        }

        return .success((path, fill))
    }

    /// PR#10-fix blocker 5: Return error for animated shape paths instead of silent nil
    private static func buildShapePath(_ property: LottieAnimatedProperty) -> Result<TrackPath?, ImportError> {
        guard let value = property.k else { return .success(nil) }

        // PR#10-fix blocker 5: animated shape paths return LOTTIE_UNSUPPORTED
        if property.isAnimated {
            return .failure(.lottieUnsupported(
                message: "lottie: animated shape path is not supported"
            ))
        }

        // Parse constant shape data
        switch value {
        case .shape(let shapeData):
            guard let vertices = shapeData.v, !vertices.isEmpty else { return .success(nil) }

            let pathValue = PathValue(
                c: shapeData.c ?? false,
                p: vertices,
                i: shapeData.i ?? vertices.map { _ in [0.0, 0.0] },
                o: shapeData.o ?? vertices.map { _ in [0.0, 0.0] }
            )
            return .success(TrackPath(t: "path", v: pathValue, k: nil))

        case .keyframes:
            // Keyframes present but isAnimated=false means single keyframe
            // This is still considered animated data format, reject it
            return .failure(.lottieUnsupported(
                message: "lottie: animated shape path is not supported"
            ))

        default:
            return .success(nil)
        }
    }

    private static func buildRectPath(_ item: LottieShapeItem) -> TrackPath? {
        // PR#10.1 requirement B2: Convert rect to bezier path with 4 points
        // Get size from s property
        guard let sizeProp = item.s, let sizeValue = sizeProp.k else { return nil }

        let size: [Float]
        switch sizeValue {
        case .array(let arr):
            size = arr
        case .number(let num):
            size = [num, num]
        case .keyframes(let keyframes):
            // For animated rect, use first keyframe value
            if let first = keyframes.first, let s = first.s?.asArray {
                size = s
            } else {
                return nil
            }
        case .shape:
            return nil
        }

        guard size.count >= 2 else { return nil }

        let w = size[0]
        let h = size[1]

        // Get position from p property (defaults to [0, 0])
        var pos: [Float] = [0, 0]
        if let posProp = item.p, let posValue = posProp.k {
            switch posValue {
            case .array(let arr):
                pos = arr
            case .number(let num):
                pos = [num, num]
            case .keyframes(let keyframes):
                if let first = keyframes.first, let s = first.s?.asArray {
                    pos = s
                }
            case .shape:
                break
            }
        }

        // Build rectangle vertices centered on position
        // Lottie rects are centered on position
        let halfW = w / 2
        let halfH = h / 2
        let cx = pos.count > 0 ? pos[0] : 0
        let cy = pos.count > 1 ? pos[1] : 0

        let vertices: [[Float]] = [
            [cx - halfW, cy - halfH],  // top-left
            [cx + halfW, cy - halfH],  // top-right
            [cx + halfW, cy + halfH],  // bottom-right
            [cx - halfW, cy + halfH]   // bottom-left
        ]

        // Zero tangents for straight lines
        let zeroTangents: [[Float]] = [[0, 0], [0, 0], [0, 0], [0, 0]]

        let pathValue = PathValue(c: true, p: vertices, i: zeroTangents, o: zeroTangents)
        return TrackPath(t: "path", v: pathValue, k: nil)
    }

    /// PR#28: Convert ellipse to bezier path with 4 points.
    /// Uses cubic bezier approximation of circle/ellipse with kappa = 0.5522847498.
    private static func buildEllipsePath(_ item: LottieShapeItem) -> TrackPath? {
        // Get size from s property (width, height of ellipse bounding box)
        guard let sizeProp = item.s, let sizeValue = sizeProp.k else { return nil }

        let size: [Float]
        switch sizeValue {
        case .array(let arr):
            size = arr
        case .number(let num):
            size = [num, num]
        case .keyframes(let keyframes):
            // For animated ellipse, use first keyframe value
            if let first = keyframes.first, let s = first.s?.asArray {
                size = s
            } else {
                return nil
            }
        case .shape:
            return nil
        }

        guard size.count >= 2 else { return nil }

        let w = size[0]
        let h = size[1]
        let rx = w / 2  // x radius
        let ry = h / 2  // y radius

        // Get position from p property (defaults to [0, 0])
        var pos: [Float] = [0, 0]
        if let posProp = item.p, let posValue = posProp.k {
            switch posValue {
            case .array(let arr):
                pos = arr
            case .number(let num):
                pos = [num, num]
            case .keyframes(let keyframes):
                if let first = keyframes.first, let s = first.s?.asArray {
                    pos = s
                }
            case .shape:
                break
            }
        }

        let cx = pos.count > 0 ? pos[0] : 0
        let cy = pos.count > 1 ? pos[1] : 0

        // Cubic bezier approximation of ellipse using kappa constant
        // kappa = 4 * (sqrt(2) - 1) / 3 ≈ 0.5522847498
        // This gives a very close approximation to a true ellipse
        let kappa: Float = 0.5522847498

        // Handle points for bezier curves (tangent offset from radius)
        let hx = rx * kappa  // horizontal tangent offset
        let hy = ry * kappa  // vertical tangent offset

        // 4 vertices: right, bottom, left, top (clockwise from right)
        let vertices: [[Float]] = [
            [cx + rx, cy],       // right
            [cx, cy + ry],       // bottom
            [cx - rx, cy],       // left
            [cx, cy - ry]        // top
        ]

        // In tangents (relative to vertex, coming INTO the vertex)
        // For smooth curves, in tangent is perpendicular to radius at that point
        let inTangents: [[Float]] = [
            [0, -hy],            // right: comes from above
            [hx, 0],             // bottom: comes from right
            [0, hy],             // left: comes from below
            [-hx, 0]             // top: comes from left
        ]

        // Out tangents (relative to vertex, going OUT from the vertex)
        let outTangents: [[Float]] = [
            [0, hy],             // right: goes to below
            [-hx, 0],            // bottom: goes to left
            [0, -hy],            // left: goes to above
            [hx, 0]              // top: goes to right
        ]

        let pathValue = PathValue(c: true, p: vertices, i: inTangents, o: outTangents)
        return TrackPath(t: "path", v: pathValue, k: nil)
    }

    private static func buildFillSpec(_ item: LottieShapeItem) -> FillSpec? {
        guard let colorProp = item.c else { return nil }

        let color = buildColorTrack(colorProp)
        let opacity = item.o.flatMap { buildOpacityTrack($0) }

        return FillSpec(color: color, opacity: opacity)
    }

    private static func buildColorTrack(_ property: LottieAnimatedProperty) -> TrackColor {
        guard let value = property.k else {
            return TrackColor.constant([1, 1, 1, 1])
        }

        if property.isAnimated {
            guard case .keyframes(let keyframes) = value else {
                return TrackColor.constant([1, 1, 1, 1])
            }
            let sceneKeyframes: [KeyframeColor] = keyframes.compactMap { kf in
                guard let frame = kf.t, let s = kf.s?.asArray else { return nil }
                // Lottie colors are RGB 0-1, add alpha
                var rgba = s
                if rgba.count == 3 {
                    rgba.append(1.0)
                }
                return KeyframeColor(f: Int(frame), v: rgba)
            }
            return TrackColor(t: "color", v: nil, k: sceneKeyframes)
        } else {
            switch value {
            case .array(let arr):
                var rgba = arr
                if rgba.count == 3 {
                    rgba.append(1.0)
                }
                return TrackColor.constant(rgba)
            default:
                return TrackColor.constant([1, 1, 1, 1])
            }
        }
    }

    // MARK: - Resources

    private static func buildResources(_ animation: LottieAnimation) -> SceneIRResources? {
        guard let assets = animation.assets else { return nil }

        var images: [String: ImageResource] = [:]
        var precomps: [String: PrecompResource] = [:]

        for asset in assets {
            if asset.isImage {
                let uri = buildImageUri(asset)
                let resource = ImageResource(
                    w: asset.w ?? 0,
                    h: asset.h ?? 0,
                    uri: uri,
                    cs: "srgb",
                    alpha: "straight"
                )
                images[asset.id] = resource
            } else if asset.isPrecomp {
                if let layers = asset.layers {
                    // Create nested animation for precomp
                    let nestedAnimation = LottieAnimation(
                        fr: animation.fr,
                        ip: animation.ip,
                        op: animation.op,
                        w: asset.w ?? animation.w,
                        h: asset.h ?? animation.h,
                        layers: layers
                    )

                    // Compile nested animation
                    if case .success(let nestedSceneIR) = compile(nestedAnimation) {
                        precomps[asset.id] = PrecompResource(sceneIR: nestedSceneIR)
                    }
                }
            }
        }

        if images.isEmpty && precomps.isEmpty {
            return nil
        }

        return SceneIRResources(
            images: images.isEmpty ? nil : images,
            precomps: precomps.isEmpty ? nil : precomps
        )
    }

    private static func buildImageUri(_ asset: LottieAsset) -> String {
        if let u = asset.u, let p = asset.p {
            return "bundle://\(u)\(p)"
        } else if let p = asset.p {
            return "bundle://\(p)"
        } else {
            return "bundle://\(asset.id)"
        }
    }

    // MARK: - Vec2 Normalization (PR#11)

    /// Normalizes array to vec2: drops Z and any extra components.
    /// - len >= 2 → [arr[0], arr[1]]
    /// - len == 1 → [arr[0], arr[0]]
    /// - len == 0 → error ANIMATION_INVALID
    private static func normalizeVec2(_ arr: [Float]) -> Result<[Float], ImportError> {
        if arr.count >= 2 {
            return .success([arr[0], arr[1]])
        } else if arr.count == 1 {
            return .success([arr[0], arr[0]])
        } else {
            return .failure(.animationInvalid(
                message: "lottie: vec2 value has no components"
            ))
        }
    }

    // MARK: - Helpers

    private static func isRenderable(_ layer: LottieLayer) -> Bool {
        switch layer.ty {
        case .image, .shape, .precomp:
            return true
        case .null:
            return false
        default:
            return false
        }
    }

    // MARK: - RenderOrder with Matte Adjacency (PR#10-fix blocker 3)

    /// Builds renderOrder ensuring matte adjacency.
    /// - If layer L has tt (track matte), matte layer (previous in Lottie order) must immediately precede L in renderOrder.
    /// - Matte layers are always added to renderOrder even if they would normally be excluded (e.g., null layers).
    ///
    /// Lottie order: [matte, base, ...] where base.tt points to using matte above it.
    /// In reversed order (for SceneIR): we process from bottom to top.
    private static func buildRenderOrder(layers: [LottieLayer], animation: LottieAnimation) -> [String] {
        var renderOrder: [String] = []
        var addedToRenderOrder = Set<String>()

        // Build index map for quick lookup: ind -> layer
        var layerByInd: [Int: LottieLayer] = [:]
        for layer in animation.layers {
            if let ind = layer.ind {
                layerByInd[ind] = layer
            }
        }

        // Process layers in reversed order (bottom to top for SceneIR)
        for layer in layers {
            guard let ind = layer.ind else { continue }
            let nodeId = "l_\(ind)"

            // Skip if already added (e.g., as matte for another layer)
            if addedToRenderOrder.contains(nodeId) {
                continue
            }

            // Check if this layer has a track matte (tt != 0)
            if let tt = layer.tt, tt != 0 {
                // Find matte layer (layer immediately above in Lottie order, i.e., index - 1)
                if let lottieIndex = animation.layers.firstIndex(where: { $0.ind == ind }),
                   lottieIndex > 0 {
                    let matteLayer = animation.layers[lottieIndex - 1]
                    if let matteInd = matteLayer.ind {
                        let matteNodeId = "l_\(matteInd)"

                        // Add matte first (if not already added)
                        if !addedToRenderOrder.contains(matteNodeId) {
                            renderOrder.append(matteNodeId)
                            addedToRenderOrder.insert(matteNodeId)
                        }
                    }
                }
            }

            // Add current layer if it's renderable OR if it's a matte for another layer
            // (Matte layers get added above when processing the base layer)
            if isRenderable(layer) {
                renderOrder.append(nodeId)
                addedToRenderOrder.insert(nodeId)
            }
        }

        return renderOrder
    }
}
