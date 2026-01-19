import Foundation

// MARK: - SceneIR v1 Model
// Based on SceneIR Specification v1.0

// MARK: - Container

/// SceneIR container - единственный исполняемый формат движка.
public struct SceneIR: Codable, Equatable {
    public let version: Int
    public let requires: [String]
    public let canvas: SceneIRCanvas
    public var nodes: [SceneIRNode]
    public var renderOrder: [String]
    public let resources: SceneIRResources?

    public init(
        version: Int = 1,
        requires: [String] = ["core.v1"],
        canvas: SceneIRCanvas,
        nodes: [SceneIRNode] = [],
        renderOrder: [String] = [],
        resources: SceneIRResources? = nil
    ) {
        self.version = version
        self.requires = requires
        self.canvas = canvas
        self.nodes = nodes
        self.renderOrder = renderOrder
        self.resources = resources
    }
}

// MARK: - Canvas

/// SceneIR canvas definition.
/// v1 fixed profile: 1080×1920 @ 30fps.
public struct SceneIRCanvas: Codable, Equatable {
    public let width: Int
    public let height: Int
    public let fps: Int
    public let frameCount: Int

    public init(width: Int, height: Int, fps: Int, frameCount: Int) {
        self.width = width
        self.height = height
        self.fps = fps
        self.frameCount = frameCount
    }
}

// MARK: - Node Type

/// Known node types in SceneIR v1.
public enum NodeType: String, Codable, Equatable {
    case group
    case null
    case image
    case shape
    case precomp

    /// PR#22-fixup: Returns true if this node type should appear in renderOrder.
    /// Renderable types produce visual output and must be in renderOrder.
    /// Non-renderable types (containers) are not in renderOrder.
    public var isRenderable: Bool {
        switch self {
        case .image, .shape, .precomp:
            return true
        case .group, .null:
            return false
        @unknown default:
            return false
        }
    }
}

// MARK: - Node

/// SceneIR node - единая структура для всех типов нод.
/// Type-specific поля (res/ref/path/fill/time) читаются из корня ноды, не из вложенного payload объекта.
public struct SceneIRNode: Equatable {
    public let id: String
    public let ty: NodeType
    public let parent: String?
    public let name: String?
    public let tr: NodeTransform?

    /// Frame when node becomes active (inclusive). Optional per spec.
    public let `in`: Int?

    /// Frame when node becomes inactive (exclusive). Optional per spec.
    public let out: Int?

    /// Time offset (like Lottie `st`). Optional per spec.
    public let start: Int?

    /// Type-specific payload (image/shape/precomp data).
    /// Built from fields in node root based on ty.
    public let payload: NodePayload?

    /// MaskStack - masks applied to this node in order.
    /// Per SceneIR Spec v1 Section 7.1.
    public let masks: [Mask]?

    /// Track Matte reference - matte node must immediately precede this node in renderOrder.
    /// Per SceneIR Spec v1 Section 7.2.
    public let matte: TrackMatte?

    /// Extension data (ignored in v1, placeholder).
    public let ext: [String: String]?

    /// Time track for precomp nodes. Required for ty == .precomp.
    /// In v1, must be constant 0.0 (no time remapping).
    /// PR#18: Added per SceneIR Spec v1.
    public let time: TrackFloat?

    public init(
        id: String,
        ty: NodeType,
        parent: String? = nil,
        name: String? = nil,
        tr: NodeTransform? = nil,
        in inFrame: Int? = nil,
        out: Int? = nil,
        start: Int? = nil,
        payload: NodePayload? = nil,
        masks: [Mask]? = nil,
        matte: TrackMatte? = nil,
        ext: [String: String]? = nil,
        time: TrackFloat? = nil
    ) {
        self.id = id
        self.ty = ty
        self.parent = parent
        self.name = name
        self.tr = tr
        self.in = inFrame
        self.out = out
        self.start = start
        self.payload = payload
        self.masks = masks
        self.matte = matte
        self.ext = ext
        self.time = time
    }

    // Custom CodingKeys - type-specific fields are in node root
    private enum CodingKeys: String, CodingKey {
        case id, ty, parent, name, tr
        case `in` = "in"
        case out, start
        case masks, matte
        case ext
        // Type-specific fields (read from node root based on ty)
        case res   // for image
        case ref   // for precomp
        case time  // for precomp (PR#18)
        case path  // for shape
        case fill  // for shape
    }
}

// MARK: - SceneIRNode Codable

extension SceneIRNode: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        // Common fields
        id = try container.decode(String.self, forKey: .id)
        ty = try container.decode(NodeType.self, forKey: .ty)
        parent = try container.decodeIfPresent(String.self, forKey: .parent)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        tr = try container.decodeIfPresent(NodeTransform.self, forKey: .tr)
        `in` = try container.decodeIfPresent(Int.self, forKey: .in)
        out = try container.decodeIfPresent(Int.self, forKey: .out)
        start = try container.decodeIfPresent(Int.self, forKey: .start)
        masks = try container.decodeIfPresent([Mask].self, forKey: .masks)
        matte = try container.decodeIfPresent(TrackMatte.self, forKey: .matte)
        ext = try container.decodeIfPresent([String: String].self, forKey: .ext)

        // Build payload from type-specific fields in node root
        switch ty {
        case .image:
            if let res = try container.decodeIfPresent(String.self, forKey: .res) {
                payload = .image(ImagePayload(res: res))
            } else {
                payload = nil
            }
            time = nil

        case .precomp:
            if let ref = try container.decodeIfPresent(String.self, forKey: .ref) {
                payload = .precomp(PrecompPayload(ref: ref))
            } else {
                payload = nil
            }
            // PR#18: decode time for precomp
            time = try container.decodeIfPresent(TrackFloat.self, forKey: .time)

        case .shape:
            let path = try container.decodeIfPresent(TrackPath.self, forKey: .path)
            let fill = try container.decodeIfPresent(FillSpec.self, forKey: .fill)
            if path != nil || fill != nil {
                payload = .shape(ShapePayload(path: path, fill: fill))
            } else {
                payload = nil
            }
            time = nil

        case .group, .null:
            payload = nil
            time = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        // Common fields
        try container.encode(id, forKey: .id)
        try container.encode(ty, forKey: .ty)
        try container.encodeIfPresent(parent, forKey: .parent)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(tr, forKey: .tr)
        try container.encodeIfPresent(`in`, forKey: .in)
        try container.encodeIfPresent(out, forKey: .out)
        try container.encodeIfPresent(start, forKey: .start)
        try container.encodeIfPresent(masks, forKey: .masks)
        try container.encodeIfPresent(matte, forKey: .matte)
        try container.encodeIfPresent(ext, forKey: .ext)

        // Type-specific fields to node root
        if let payload = payload {
            switch payload {
            case .image(let imagePayload):
                try container.encode(imagePayload.res, forKey: .res)
            case .precomp(let precompPayload):
                try container.encode(precompPayload.ref, forKey: .ref)
                // PR#18: encode time for precomp
                try container.encodeIfPresent(time, forKey: .time)
            case .shape(let shapePayload):
                try container.encodeIfPresent(shapePayload.path, forKey: .path)
                try container.encodeIfPresent(shapePayload.fill, forKey: .fill)
            }
        }
    }
}

// MARK: - Node Payload

/// Type-specific payload for nodes.
/// Only image, shape, precomp have payloads. group and null do not.
/// Note: This enum is NOT directly Codable - SceneIRNode handles encoding/decoding
/// by reading type-specific fields from/to node root.
public enum NodePayload: Equatable {
    case image(ImagePayload)
    case shape(ShapePayload)
    case precomp(PrecompPayload)
}

/// Image node payload.
public struct ImagePayload: Codable, Equatable {
    /// Resource ID referencing resources.images.
    public let res: String

    public init(res: String) {
        self.res = res
    }
}

/// Shape node payload (fill-only in v1).
/// path and fill are optional for parsing, but validator requires them.
/// PR#4: path is TrackPath (can be animated), not just PathValue.
public struct ShapePayload: Codable, Equatable {
    public let path: TrackPath?
    public let fill: FillSpec?

    public init(path: TrackPath?, fill: FillSpec?) {
        self.path = path
        self.fill = fill
    }
}

/// Precomp node payload.
public struct PrecompPayload: Codable, Equatable {
    /// Reference to resources.precomps.
    public let ref: String

    public init(ref: String) {
        self.ref = ref
    }
}

// MARK: - Transform

/// Node transform.
public struct NodeTransform: Codable, Equatable {
    /// Position (vec2).
    public let p: TrackVec2?
    /// Rotation in radians.
    public let r: TrackFloat?
    /// Scale (vec2).
    public let s: TrackVec2?
    /// Anchor point in Local Space (vec2).
    public let a: TrackVec2?
    /// Opacity (0…1).
    public let o: TrackFloat?

    public init(
        p: TrackVec2? = nil,
        r: TrackFloat? = nil,
        s: TrackVec2? = nil,
        a: TrackVec2? = nil,
        o: TrackFloat? = nil
    ) {
        self.p = p
        self.r = r
        self.s = s
        self.a = a
        self.o = o
    }
}

// MARK: - Tracks (without generics)

/// Float track - constant or animated.
public struct TrackFloat: Codable, Equatable {
    /// Track type identifier.
    public let t: String
    /// Constant value (if not animated).
    public let v: Float?
    /// Keyframes (if animated).
    public var k: [KeyframeFloat]?

    public init(t: String = "float", v: Float? = nil, k: [KeyframeFloat]? = nil) {
        self.t = t
        self.v = v
        self.k = k
    }

    /// Creates a constant track.
    public static func constant(_ value: Float) -> TrackFloat {
        TrackFloat(t: "float", v: value, k: nil)
    }
}

/// Vec2 track - constant or animated.
public struct TrackVec2: Codable, Equatable {
    public let t: String
    public let v: [Float]?
    public var k: [KeyframeVec2]?

    public init(t: String = "vec2", v: [Float]? = nil, k: [KeyframeVec2]? = nil) {
        self.t = t
        self.v = v
        self.k = k
    }

    public static func constant(_ value: [Float]) -> TrackVec2 {
        TrackVec2(t: "vec2", v: value, k: nil)
    }
}

/// Color track - constant or animated.
public struct TrackColor: Codable, Equatable {
    public let t: String
    public let v: [Float]?
    public var k: [KeyframeColor]?

    public init(t: String = "color", v: [Float]? = nil, k: [KeyframeColor]? = nil) {
        self.t = t
        self.v = v
        self.k = k
    }

    public static func constant(_ value: [Float]) -> TrackColor {
        TrackColor(t: "color", v: value, k: nil)
    }
}

/// Path track - constant or animated.
public struct TrackPath: Codable, Equatable {
    public let t: String
    public let v: PathValue?
    public var k: [KeyframePath]?

    public init(t: String = "path", v: PathValue? = nil, k: [KeyframePath]? = nil) {
        self.t = t
        self.v = v
        self.k = k
    }
}

// MARK: - Keyframes

/// Float keyframe.
public struct KeyframeFloat: Codable, Equatable {
    /// Frame number.
    public let f: Int
    /// Value at this frame.
    public let v: Float
    /// Hold keyframe (no interpolation).
    public let h: Bool?
    /// Easing (bezier handles).
    public let e: Easing?

    public init(f: Int, v: Float, h: Bool? = nil, e: Easing? = nil) {
        self.f = f
        self.v = v
        self.h = h
        self.e = e
    }
}

/// Vec2 keyframe.
public struct KeyframeVec2: Codable, Equatable {
    public let f: Int
    public let v: [Float]
    public let h: Bool?
    public let e: Easing?

    public init(f: Int, v: [Float], h: Bool? = nil, e: Easing? = nil) {
        self.f = f
        self.v = v
        self.h = h
        self.e = e
    }
}

/// Color keyframe.
public struct KeyframeColor: Codable, Equatable {
    public let f: Int
    public let v: [Float]
    public let h: Bool?
    public let e: Easing?

    public init(f: Int, v: [Float], h: Bool? = nil, e: Easing? = nil) {
        self.f = f
        self.v = v
        self.h = h
        self.e = e
    }
}

/// Path keyframe.
public struct KeyframePath: Codable, Equatable {
    public let f: Int
    public let v: PathValue
    public let h: Bool?
    public let e: Easing?

    public init(f: Int, v: PathValue, h: Bool? = nil, e: Easing? = nil) {
        self.f = f
        self.v = v
        self.h = h
        self.e = e
    }
}

/// Bezier easing handles.
public struct Easing: Codable, Equatable {
    public let `in`: [Float]
    public let out: [Float]

    public init(in inHandle: [Float], out: [Float]) {
        self.in = inHandle
        self.out = out
    }

    private enum CodingKeys: String, CodingKey {
        case `in` = "in"
        case out
    }
}

// MARK: - Path Value

/// Bezier path value.
public struct PathValue: Codable, Equatable {
    /// Closed path.
    public let c: Bool
    /// Points.
    public let p: [[Float]]
    /// In tangents.
    public let i: [[Float]]
    /// Out tangents.
    public let o: [[Float]]

    public init(c: Bool, p: [[Float]], i: [[Float]], o: [[Float]]) {
        self.c = c
        self.p = p
        self.i = i
        self.o = o
    }
}

// MARK: - Fill Spec

/// Fill specification for shape nodes (fill-only in v1).
public struct FillSpec: Codable, Equatable {
    public let color: TrackColor
    public let opacity: TrackFloat?

    public init(color: TrackColor, opacity: TrackFloat? = nil) {
        self.color = color
        self.opacity = opacity
    }
}

// MARK: - Masks & Mattes (SceneIR Spec v1 Section 7)

/// Mask operation mode.
public enum MaskOperation: String, Codable, Equatable {
    case add
    case subtract
    case intersect
}

/// Single mask in MaskStack.
/// Per SceneIR Spec v1 Section 7.1.
public struct Mask: Codable, Equatable {
    /// Mask operation: add, subtract, intersect.
    public let op: MaskOperation
    /// Mask path (can be animated).
    public let path: TrackPath
    /// Inverted mask flag. nil is treated as false.
    public let inv: Bool?

    public init(op: MaskOperation, path: TrackPath, inv: Bool? = nil) {
        self.op = op
        self.path = path
        self.inv = inv
    }

    /// Returns effective inverted value (nil treated as false).
    public var isInverted: Bool {
        return inv ?? false
    }
}

/// Track Matte mode.
public enum MatteMode: String, Codable, Equatable {
    case alpha
    case inverted
}

/// Track Matte reference.
/// Per SceneIR Spec v1 Section 7.2.
public struct TrackMatte: Codable, Equatable {
    /// Matte mode: alpha or inverted.
    public let mode: MatteMode
    /// Reference to matte node ID.
    public let ref: String

    public init(mode: MatteMode, ref: String) {
        self.mode = mode
        self.ref = ref
    }
}

// MARK: - Resources

/// SceneIR resources container.
public struct SceneIRResources: Codable, Equatable {
    public let images: [String: ImageResource]?
    public let precomps: [String: PrecompResource]?

    public init(
        images: [String: ImageResource]? = nil,
        precomps: [String: PrecompResource]? = nil
    ) {
        self.images = images
        self.precomps = precomps
    }
}

/// Image resource.
public struct ImageResource: Codable, Equatable {
    public let w: Int
    public let h: Int
    public let uri: String
    public let cs: String
    public let alpha: String

    public init(w: Int, h: Int, uri: String, cs: String = "srgb", alpha: String = "straight") {
        self.w = w
        self.h = h
        self.uri = uri
        self.cs = cs
        self.alpha = alpha
    }
}

/// Precomp resource - contains nested SceneIR.
public struct PrecompResource: Codable, Equatable {
    public let sceneIR: SceneIR

    public init(sceneIR: SceneIR) {
        self.sceneIR = sceneIR
    }
}
