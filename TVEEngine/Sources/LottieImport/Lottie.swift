import Foundation

// MARK: - Lottie Model
// Based on Lottie Import Specification v1.0

// MARK: - JSONValue (decode-compat for arbitrary JSON)

/// Minimal JSON value type for decode-compat fields like `props`.
/// PR#12: Used only for decoding, not for compiler/validator logic.
public enum JSONValue: Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

extension JSONValue: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([JSONValue].self) {
            self = .array(array)
        } else if let object = try? container.decode([String: JSONValue].self) {
            self = .object(object)
        } else {
            throw DecodingError.typeMismatch(
                JSONValue.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Cannot decode JSONValue")
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }
}

// MARK: - LottieAnimation

/// Lottie animation composition (root).
public struct LottieAnimation: Codable, Equatable {
    /// Animation version string (e.g. "5.7.4").
    public let v: String?
    /// Frame rate.
    public let fr: Float
    /// In point (start frame).
    public let ip: Float
    /// Out point (end frame).
    public let op: Float
    /// Composition width.
    public let w: Int
    /// Composition height.
    public let h: Int
    /// Animation name.
    public let nm: String?
    /// Layers array.
    public let layers: [LottieLayer]
    /// Assets array.
    public let assets: [LottieAsset]?
    /// Markers (FORBIDDEN per spec).
    public let markers: [LottieMarker]?

    // MARK: Decode-compat fields (PR#12)
    /// 3D flag (decode-compat, ignored).
    public let ddd: Int?
    /// Props object (decode-compat, ignored).
    public let props: [String: JSONValue]?

    public init(
        v: String? = nil,
        fr: Float,
        ip: Float,
        op: Float,
        w: Int,
        h: Int,
        nm: String? = nil,
        layers: [LottieLayer] = [],
        assets: [LottieAsset]? = nil,
        markers: [LottieMarker]? = nil,
        ddd: Int? = nil,
        props: [String: JSONValue]? = nil
    ) {
        self.v = v
        self.fr = fr
        self.ip = ip
        self.op = op
        self.w = w
        self.h = h
        self.nm = nm
        self.layers = layers
        self.assets = assets
        self.markers = markers
        self.ddd = ddd
        self.props = props
    }
}

// MARK: - Layer Types

/// Lottie layer type enum.
public enum LottieLayerType: Int, Codable, Equatable {
    case precomp = 0
    case solid = 1
    case image = 2
    case null = 3
    case shape = 4
    case text = 5
    case audio = 6
    case videoPlaceholder = 7
    case imageSequence = 8
    case video = 9
    case imagePlaceholder = 10
    case guide = 11
    case adjustment = 12
    case camera = 13
    case light = 14
    case data = 15
}

/// Lottie layer (unified structure for all layer types).
public struct LottieLayer: Equatable {
    /// Layer type.
    public let ty: LottieLayerType
    /// Layer index (required per PR#10 spec - nil = ANIMATION_INVALID).
    public let ind: Int?
    /// Layer name.
    public let nm: String?
    /// In point frame.
    public let ip: Float
    /// Out point frame.
    public let op: Float
    /// Start time offset.
    public let st: Float?
    /// Parent layer index.
    public let parent: Int?
    /// Transform properties.
    public let ks: LottieTransform?
    /// Reference ID (for image/precomp layers).
    public let refId: String?
    /// Blend mode (bm != 0 → FORBIDDEN).
    public let bm: Int?
    /// Track matte type.
    public let tt: Int?
    /// Masks properties.
    public let masksProperties: [LottieMask]?
    /// Shape group (for shape layers).
    public let shapes: [LottieShapeItem]?
    /// Time stretch (FORBIDDEN).
    public let sr: Float?
    /// Auto-orient (for transform).
    public let ao: Int?
    /// Has mask flag.
    public let hasMask: Bool?

    // MARK: Decode-compat fields (PR#12)
    /// 3D layer flag (decode-compat, ignored).
    public let ddd: Int?
    /// CSS class (decode-compat, ignored).
    public let cl: String?
    /// Precomp width (decode-compat, ignored in layer context).
    public let layerWidth: Int?
    /// Precomp height (decode-compat, ignored in layer context).
    public let layerHeight: Int?
    /// Track matte definition flag (decode-compat, ignored).
    public let td: Int?
    /// Collapse transform (decode-compat, ignored).
    public let ct: Int?
    /// Track matte parent (decode-compat, ignored).
    public let tp: Int?

    public init(
        ty: LottieLayerType,
        ind: Int? = nil,
        nm: String? = nil,
        ip: Float,
        op: Float,
        st: Float? = nil,
        parent: Int? = nil,
        ks: LottieTransform? = nil,
        refId: String? = nil,
        bm: Int? = nil,
        tt: Int? = nil,
        masksProperties: [LottieMask]? = nil,
        shapes: [LottieShapeItem]? = nil,
        sr: Float? = nil,
        ao: Int? = nil,
        hasMask: Bool? = nil,
        ddd: Int? = nil,
        cl: String? = nil,
        layerWidth: Int? = nil,
        layerHeight: Int? = nil,
        td: Int? = nil,
        ct: Int? = nil,
        tp: Int? = nil
    ) {
        self.ty = ty
        self.ind = ind
        self.nm = nm
        self.ip = ip
        self.op = op
        self.st = st
        self.parent = parent
        self.ks = ks
        self.refId = refId
        self.bm = bm
        self.tt = tt
        self.masksProperties = masksProperties
        self.shapes = shapes
        self.sr = sr
        self.ao = ao
        self.hasMask = hasMask
        self.ddd = ddd
        self.cl = cl
        self.layerWidth = layerWidth
        self.layerHeight = layerHeight
        self.td = td
        self.ct = ct
        self.tp = tp
    }
}

// MARK: - LottieLayer Codable

extension LottieLayer: Codable {
    private enum CodingKeys: String, CodingKey {
        case ty, ind, nm, ip, op, st, parent, ks, refId, bm, tt
        case masksProperties, shapes, sr, ao, hasMask
        // PR#12 decode-compat fields
        case ddd, cl
        case layerWidth = "w"
        case layerHeight = "h"
        case td, ct, tp
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ty = try container.decode(LottieLayerType.self, forKey: .ty)
        ind = try container.decodeIfPresent(Int.self, forKey: .ind)
        nm = try container.decodeIfPresent(String.self, forKey: .nm)
        ip = try container.decode(Float.self, forKey: .ip)
        op = try container.decode(Float.self, forKey: .op)
        st = try container.decodeIfPresent(Float.self, forKey: .st)
        parent = try container.decodeIfPresent(Int.self, forKey: .parent)
        ks = try container.decodeIfPresent(LottieTransform.self, forKey: .ks)
        refId = try container.decodeIfPresent(String.self, forKey: .refId)
        bm = try container.decodeIfPresent(Int.self, forKey: .bm)
        tt = try container.decodeIfPresent(Int.self, forKey: .tt)
        masksProperties = try container.decodeIfPresent([LottieMask].self, forKey: .masksProperties)
        shapes = try container.decodeIfPresent([LottieShapeItem].self, forKey: .shapes)
        sr = try container.decodeIfPresent(Float.self, forKey: .sr)
        ao = try container.decodeIfPresent(Int.self, forKey: .ao)
        hasMask = try container.decodeIfPresent(Bool.self, forKey: .hasMask)
        // PR#12 decode-compat fields
        ddd = try container.decodeIfPresent(Int.self, forKey: .ddd)
        cl = try container.decodeIfPresent(String.self, forKey: .cl)
        layerWidth = try container.decodeIfPresent(Int.self, forKey: .layerWidth)
        layerHeight = try container.decodeIfPresent(Int.self, forKey: .layerHeight)
        td = try container.decodeIfPresent(Int.self, forKey: .td)
        ct = try container.decodeIfPresent(Int.self, forKey: .ct)
        tp = try container.decodeIfPresent(Int.self, forKey: .tp)
    }
}

// MARK: - Transform

/// Lottie transform properties.
public struct LottieTransform: Codable, Equatable {
    /// Position.
    public let p: LottieAnimatedProperty?
    /// Scale (in percent, e.g. 100 = 1.0).
    public let s: LottieAnimatedProperty?
    /// Rotation (degrees).
    public let r: LottieAnimatedProperty?
    /// Anchor point.
    public let a: LottieAnimatedProperty?
    /// Opacity (0-100).
    public let o: LottieAnimatedProperty?
    /// Skew (FORBIDDEN).
    public let sk: LottieAnimatedProperty?
    /// Skew axis (FORBIDDEN).
    public let sa: LottieAnimatedProperty?

    public init(
        p: LottieAnimatedProperty? = nil,
        s: LottieAnimatedProperty? = nil,
        r: LottieAnimatedProperty? = nil,
        a: LottieAnimatedProperty? = nil,
        o: LottieAnimatedProperty? = nil,
        sk: LottieAnimatedProperty? = nil,
        sa: LottieAnimatedProperty? = nil
    ) {
        self.p = p
        self.s = s
        self.r = r
        self.a = a
        self.o = o
        self.sk = sk
        self.sa = sa
    }
}

// MARK: - Animated Property

/// Lottie animated property (can be constant or keyframed).
public struct LottieAnimatedProperty: Codable, Equatable {
    /// Animated flag.
    public let a: Int?
    /// Constant value (when not animated).
    public let k: LottieValue?
    /// Expression (FORBIDDEN).
    public let x: String?

    // MARK: Decode-compat fields (PR#12)
    /// Property index (decode-compat, ignored).
    public let ix: Int?
    /// Separate dimensions link (decode-compat, ignored).
    public let l: Int?

    public init(a: Int? = nil, k: LottieValue? = nil, x: String? = nil, ix: Int? = nil, l: Int? = nil) {
        self.a = a
        self.k = k
        self.x = x
        self.ix = ix
        self.l = l
    }

    /// Returns true if this property is animated (has keyframes).
    public var isAnimated: Bool {
        return a == 1
    }
}

/// Lottie value - can be array, number, keyframes, or shape data.
public enum LottieValue: Equatable {
    case number(Float)
    case array([Float])
    case keyframes([LottieKeyframe])
    case shape(LottieShapeData)
}

/// Lottie shape/path data for masks and shapes.
public struct LottieShapeData: Codable, Equatable {
    /// Closed path flag.
    public let c: Bool?
    /// Vertices array [[x, y], ...].
    public let v: [[Float]]?
    /// In tangents (relative to vertex) [[x, y], ...].
    public let i: [[Float]]?
    /// Out tangents (relative to vertex) [[x, y], ...].
    public let o: [[Float]]?

    public init(c: Bool? = nil, v: [[Float]]? = nil, i: [[Float]]? = nil, o: [[Float]]? = nil) {
        self.c = c
        self.v = v
        self.i = i
        self.o = o
    }
}

extension LottieValue: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        // Try to decode as Float
        if let value = try? container.decode(Float.self) {
            self = .number(value)
            return
        }

        // Try to decode as array of floats
        if let array = try? container.decode([Float].self) {
            self = .array(array)
            return
        }

        // Try to decode as shape data (for mask paths)
        if let shapeData = try? container.decode(LottieShapeData.self) {
            self = .shape(shapeData)
            return
        }

        // Try to decode as keyframes
        if let keyframes = try? container.decode([LottieKeyframe].self) {
            self = .keyframes(keyframes)
            return
        }

        throw DecodingError.typeMismatch(
            LottieValue.self,
            DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Cannot decode LottieValue"
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .number(let value):
            try container.encode(value)
        case .array(let array):
            try container.encode(array)
        case .keyframes(let keyframes):
            try container.encode(keyframes)
        case .shape(let shapeData):
            try container.encode(shapeData)
        }
    }
}

// MARK: - Keyframe

/// Lottie keyframe value - can be array of floats or shape data.
/// PR#10-fix blocker 6: Support both transform keyframes ([Float]) and shape keyframes (LottieShapeData).
public enum LottieKeyframeValue: Equatable {
    case array([Float])
    case shape(LottieShapeData)

    /// Returns array value if this is an array keyframe, nil otherwise.
    public var asArray: [Float]? {
        if case .array(let arr) = self {
            return arr
        }
        return nil
    }

    /// Returns shape data if this is a shape keyframe, nil otherwise.
    public var asShape: LottieShapeData? {
        if case .shape(let data) = self {
            return data
        }
        return nil
    }
}

extension LottieKeyframeValue: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        // Try to decode as shape data first (more specific)
        if let shapeData = try? container.decode(LottieShapeData.self) {
            self = .shape(shapeData)
            return
        }

        // Try to decode as array of floats
        if let array = try? container.decode([Float].self) {
            self = .array(array)
            return
        }

        throw DecodingError.typeMismatch(
            LottieKeyframeValue.self,
            DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Cannot decode LottieKeyframeValue - expected array or shape data"
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .array(let arr):
            try container.encode(arr)
        case .shape(let data):
            try container.encode(data)
        }
    }
}

/// Lottie keyframe.
public struct LottieKeyframe: Codable, Equatable {
    /// Start value - can be [Float] for transforms or LottieShapeData for shapes.
    public let s: LottieKeyframeValue?
    /// End value (older format) - can be [Float] for transforms or LottieShapeData for shapes.
    public let e: LottieKeyframeValue?
    /// Time (frame number).
    public let t: Float?
    /// Hold keyframe.
    public let h: Int?
    /// In tangent (bezier).
    public let i: LottieBezierHandle?
    /// Out tangent (bezier).
    public let o: LottieBezierHandle?

    // MARK: Decode-compat fields (PR#12)
    /// Spatial tangent in (decode-compat, ignored).
    public let ti: [Float]?
    /// Spatial tangent out (decode-compat, ignored).
    public let to: [Float]?

    public init(
        s: LottieKeyframeValue? = nil,
        e: LottieKeyframeValue? = nil,
        t: Float? = nil,
        h: Int? = nil,
        i: LottieBezierHandle? = nil,
        o: LottieBezierHandle? = nil,
        ti: [Float]? = nil,
        to: [Float]? = nil
    ) {
        self.s = s
        self.e = e
        self.t = t
        self.h = h
        self.i = i
        self.o = o
        self.ti = ti
        self.to = to
    }
}

/// Lottie bezier handle for easing.
public struct LottieBezierHandle: Codable, Equatable {
    /// X values.
    public let x: LottieHandleValue?
    /// Y values.
    public let y: LottieHandleValue?

    public init(x: LottieHandleValue? = nil, y: LottieHandleValue? = nil) {
        self.x = x
        self.y = y
    }
}

/// Handle value - can be single float or array.
public enum LottieHandleValue: Equatable {
    case single(Float)
    case array([Float])
}

extension LottieHandleValue: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Float.self) {
            self = .single(value)
        } else if let array = try? container.decode([Float].self) {
            self = .array(array)
        } else {
            throw DecodingError.typeMismatch(
                LottieHandleValue.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Cannot decode LottieHandleValue"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .single(let value):
            try container.encode(value)
        case .array(let array):
            try container.encode(array)
        }
    }
}

// MARK: - Mask

/// Lottie mask.
public struct LottieMask: Codable, Equatable {
    /// Mask mode: a=add, s=subtract, i=intersect.
    public let mode: String?
    /// Inverted flag.
    public let inv: Bool?
    /// Mask path (shape).
    public let pt: LottieAnimatedProperty?
    /// Opacity.
    public let o: LottieAnimatedProperty?

    // MARK: Decode-compat fields (PR#12)
    /// Mask name (decode-compat, ignored).
    public let nm: String?
    /// Mask expansion (decode-compat, ignored).
    public let x: LottieAnimatedProperty?

    public init(
        mode: String? = nil,
        inv: Bool? = nil,
        pt: LottieAnimatedProperty? = nil,
        o: LottieAnimatedProperty? = nil,
        nm: String? = nil,
        x: LottieAnimatedProperty? = nil
    ) {
        self.mode = mode
        self.inv = inv
        self.pt = pt
        self.o = o
        self.nm = nm
        self.x = x
    }
}

// MARK: - Shape Items

/// Lottie shape item type.
public enum LottieShapeType: String, Codable, Equatable {
    case group = "gr"
    case shape = "sh"
    case rect = "rc"
    case ellipse = "el"
    case fill = "fl"
    case stroke = "st"
    case gradientFill = "gf"
    case gradientStroke = "gs"
    case trim = "tm"
    case repeater = "rp"
    case transform = "tr"
    case merge = "mm"
    case roundedCorners = "rd"
    case pucker = "pb"
    case twist = "tw"
    case offsetPath = "op"
    case zigZag = "zz"
}

/// Shape property that can be either animated property or plain int (for fill rule).
/// PR#12: Fill items have `r` as int (fill rule), transform items have `r` as animated property.
public enum LottieShapePropertyOrInt: Equatable {
    case property(LottieAnimatedProperty)
    case int(Int)

    public var asProperty: LottieAnimatedProperty? {
        if case .property(let p) = self { return p }
        return nil
    }
}

extension LottieShapePropertyOrInt: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let prop = try? container.decode(LottieAnimatedProperty.self) {
            self = .property(prop)
        } else {
            throw DecodingError.typeMismatch(
                LottieShapePropertyOrInt.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected Int or LottieAnimatedProperty")
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value):
            try container.encode(value)
        case .property(let prop):
            try container.encode(prop)
        }
    }
}

/// Lottie shape item (polymorphic).
public struct LottieShapeItem: Equatable {
    /// Shape type.
    public let ty: LottieShapeType
    /// Name.
    public let nm: String?
    /// Hidden.
    public let hd: Bool?
    /// Items (for group).
    public let it: [LottieShapeItem]?
    /// Path (for shape).
    public let ks: LottieAnimatedProperty?
    /// Size (for rect/ellipse).
    public let s: LottieAnimatedProperty?
    /// Position (for rect/ellipse).
    public let p: LottieAnimatedProperty?
    /// Corner radius (for rect) OR fill rule (for fill) - polymorphic.
    public let r: LottieShapePropertyOrInt?
    /// Fill color.
    public let c: LottieAnimatedProperty?
    /// Fill/stroke opacity.
    public let o: LottieAnimatedProperty?
    /// Anchor point (for transform).
    public let a: LottieAnimatedProperty?
    /// Skew (for transform).
    public let sk: LottieAnimatedProperty?
    /// Skew axis (for transform).
    public let sa: LottieAnimatedProperty?

    // MARK: Decode-compat fields (PR#12)
    /// Blend mode (decode-compat, ignored).
    public let bm: Int?
    /// Content index (decode-compat, ignored).
    public let cix: Int?
    /// Property index (decode-compat, ignored).
    public let ix: Int?
    /// Match name (decode-compat, ignored).
    public let mn: String?
    /// Number of properties (decode-compat, ignored).
    public let np: Int?
    /// Item index (decode-compat, ignored).
    public let ind: Int?

    public init(
        ty: LottieShapeType,
        nm: String? = nil,
        hd: Bool? = nil,
        it: [LottieShapeItem]? = nil,
        ks: LottieAnimatedProperty? = nil,
        s: LottieAnimatedProperty? = nil,
        p: LottieAnimatedProperty? = nil,
        r: LottieShapePropertyOrInt? = nil,
        c: LottieAnimatedProperty? = nil,
        o: LottieAnimatedProperty? = nil,
        a: LottieAnimatedProperty? = nil,
        sk: LottieAnimatedProperty? = nil,
        sa: LottieAnimatedProperty? = nil,
        bm: Int? = nil,
        cix: Int? = nil,
        ix: Int? = nil,
        mn: String? = nil,
        np: Int? = nil,
        ind: Int? = nil
    ) {
        self.ty = ty
        self.nm = nm
        self.hd = hd
        self.it = it
        self.ks = ks
        self.s = s
        self.p = p
        self.r = r
        self.c = c
        self.o = o
        self.a = a
        self.sk = sk
        self.sa = sa
        self.bm = bm
        self.cix = cix
        self.ix = ix
        self.mn = mn
        self.np = np
        self.ind = ind
    }
}

extension LottieShapeItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case ty, nm, hd, it, ks, s, p, r, c, o, a, sk, sa
        // PR#12 decode-compat
        case bm, cix, ix, mn, np, ind
    }
}

// MARK: - Assets

/// Lottie asset (image or precomp).
public struct LottieAsset: Equatable {
    /// Asset ID.
    public let id: String
    /// Width (for images).
    public let w: Int?
    /// Height (for images).
    public let h: Int?
    /// Image path.
    public let u: String?
    /// Image filename.
    public let p: String?
    /// Embedded base64 data.
    public let e: Int?
    /// Layers (for precomps).
    public let layers: [LottieLayer]?

    // MARK: Decode-compat fields (PR#12)
    /// Asset name (decode-compat, ignored).
    public let nm: String?
    /// Frame rate for precomp (decode-compat, ignored).
    public let fr: Float?

    public init(
        id: String,
        w: Int? = nil,
        h: Int? = nil,
        u: String? = nil,
        p: String? = nil,
        e: Int? = nil,
        layers: [LottieLayer]? = nil,
        nm: String? = nil,
        fr: Float? = nil
    ) {
        self.id = id
        self.w = w
        self.h = h
        self.u = u
        self.p = p
        self.e = e
        self.layers = layers
        self.nm = nm
        self.fr = fr
    }

    /// Returns true if this is an image asset.
    public var isImage: Bool {
        return p != nil || e == 1
    }

    /// Returns true if this is a precomp asset.
    public var isPrecomp: Bool {
        return layers != nil
    }
}

extension LottieAsset: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, w, h, u, p, e, layers
        // PR#12 decode-compat
        case nm, fr
    }
}

// MARK: - Markers (FORBIDDEN)

/// Lottie marker (FORBIDDEN per spec).
public struct LottieMarker: Codable, Equatable {
    public let cm: String?
    public let tm: Float?
    public let dr: Float?

    public init(cm: String? = nil, tm: Float? = nil, dr: Float? = nil) {
        self.cm = cm
        self.tm = tm
        self.dr = dr
    }
}
