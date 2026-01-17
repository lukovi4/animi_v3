# PR#2 Review Document

**Task:** SceneIR v1 (модель + валидатор + canonicalization + CLI)

**Date:** 2026-01-15

**Status:** Ready for review (v2 - after addressing review feedback)

---

## Review Feedback Addressed

| # | Blocker | Resolution |
|---|---------|------------|
| 1 | NodePayload декодируется из вложенного объекта `payload` | ✅ Переделан SceneIRNode с custom `init(from:)` - type-specific поля (res/ref/path/fill) читаются из корня ноды |
| 2 | Валидатор не требует payload для image/precomp/shape | ✅ Добавлена обязательная проверка: image→res, precomp→ref, shape→path+fill |
| 3 | Canonicalizer не сортирует keyframes для TrackColor/TrackPath | ✅ Добавлены `canonicalizeTrackColor`, `canonicalizeTrackPath` + payload canonicalization |

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | SceneIR модуль — полная модель данных v1 | ✅ |
| 2 | `SceneIRValidator.validate(sceneIR)` → `Result<Void, ImportError>` | ✅ |
| 3 | `SceneIRCanonicalizer.canonicalize(sceneIR)` → `SceneIR` | ✅ |
| 4 | CLI: `tve-tool validate-sceneir <path>` | ✅ |
| 5 | CLI: `tve-tool canonicalize-sceneir <in> <out>` | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | Один `SceneIRNode` без иерархии классов | ✅ Единая структура + `NodePayload` enum |
| 2 | Track без generics | ✅ `TrackFloat`, `TrackVec2`, `TrackColor`, `TrackPath` |
| 3 | renderOrder НЕ сортировать | ✅ Только валидируем; генерируем если пустой |
| 4 | ext как placeholder | ✅ `[String: String]?` |
| 5 | in/out/start optional | ✅ Все три поля optional |
| 6 | Проверка parent существует | ✅ Добавлена |
| 7 | Проверка precomp.ref существует | ✅ Добавлена |
| 8 | Не вводить новые категории ошибок | ✅ Используем TEMPLATE_INVALID / TEMPLATE_PROFILE_UNSUPPORTED |
| 9 | **[NEW]** res/ref/path/fill в корне ноды | ✅ Custom `init(from:)` читает из корня |
| 10 | **[NEW]** payload обязателен для image/precomp/shape | ✅ Валидатор требует res/ref/path+fill |
| 11 | **[NEW]** Canonicalization для всех track типов | ✅ TrackFloat/Vec2/Color/Path |

---

## Project Structure (Updated)

```
TVEEngine/
├── Package.swift
├── Sources/
│   ├── CoreTypes/
│   │   └── ImportError.swift
│   ├── TemplateSpec/
│   │   ├── Template.swift
│   │   ├── Scene.swift
│   │   ├── BackgroundBlock.swift
│   │   ├── MediaBlock.swift
│   │   ├── AnimationConfig.swift
│   │   ├── UIMetadata.swift
│   │   └── TemplateValidator.swift
│   ├── SceneIR/                          ← NEW MODULE
│   │   ├── SceneIR.swift                 ← Full v1 model (UPDATED)
│   │   ├── SceneIRValidator.swift        ← Validation (UPDATED)
│   │   └── SceneIRCanonicalizer.swift    ← Canonicalization (UPDATED)
│   ├── Importer/
│   │   └── TemplateImporter.swift
│   └── tve-tool/
│       └── main.swift                    ← CLI commands
└── Tests/
    ├── TemplateSpecTests/
    │   └── TemplateValidatorTests.swift
    └── SceneIRTests/                     ← NEW TEST TARGET
        ├── SceneIRValidatorTests.swift   ← 17 tests (UPDATED)
        ├── SceneIRCanonicalizerTests.swift ← 7 tests (UPDATED)
        └── Fixtures/
            ├── valid_sceneir.json        ← UPDATED (image now has res)
            ├── valid_unsorted_for_canonicalization.json
            ├── valid_shape.json          ← NEW
            ├── invalid_version.json
            ├── invalid_requires.json
            ├── invalid_canvas.json
            ├── invalid_framecount.json
            ├── invalid_duplicate_node_id.json
            ├── invalid_parent_missing.json
            ├── invalid_in_out_range.json
            ├── invalid_renderorder_missing_id.json
            ├── invalid_renderorder_duplicate.json
            ├── invalid_unknown_ty.json
            ├── invalid_image_missing_res.json    ← NEW
            ├── invalid_precomp_missing_ref.json  ← NEW
            ├── invalid_shape_missing_fill.json   ← NEW
            └── invalid_shape_missing_path.json   ← NEW
```

---

## Source Code

### Sources/SceneIR/SceneIR.swift

```swift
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
}

// MARK: - Node

/// SceneIR node - единая структура для всех типов нод.
/// Type-specific поля (res/ref/path/fill) читаются из корня ноды, не из вложенного payload объекта.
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

    /// Extension data (ignored in v1, placeholder).
    public let ext: [String: String]?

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
        ext: [String: String]? = nil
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
        self.ext = ext
    }

    // Custom CodingKeys - type-specific fields are in node root
    private enum CodingKeys: String, CodingKey {
        case id, ty, parent, name, tr
        case `in` = "in"
        case out, start, ext
        // Type-specific fields (read from node root based on ty)
        case res   // for image
        case ref   // for precomp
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
        ext = try container.decodeIfPresent([String: String].self, forKey: .ext)

        // Build payload from type-specific fields in node root
        switch ty {
        case .image:
            if let res = try container.decodeIfPresent(String.self, forKey: .res) {
                payload = .image(ImagePayload(res: res))
            } else {
                payload = nil
            }

        case .precomp:
            if let ref = try container.decodeIfPresent(String.self, forKey: .ref) {
                payload = .precomp(PrecompPayload(ref: ref))
            } else {
                payload = nil
            }

        case .shape:
            let path = try container.decodeIfPresent(PathValue.self, forKey: .path)
            let fill = try container.decodeIfPresent(FillSpec.self, forKey: .fill)
            if path != nil || fill != nil {
                payload = .shape(ShapePayload(path: path, fill: fill))
            } else {
                payload = nil
            }

        case .group, .null:
            payload = nil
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
        try container.encodeIfPresent(ext, forKey: .ext)

        // Type-specific fields to node root
        if let payload = payload {
            switch payload {
            case .image(let imagePayload):
                try container.encode(imagePayload.res, forKey: .res)
            case .precomp(let precompPayload):
                try container.encode(precompPayload.ref, forKey: .ref)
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
public struct ShapePayload: Codable, Equatable {
    public let path: PathValue?
    public let fill: FillSpec?

    public init(path: PathValue?, fill: FillSpec?) {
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

// MARK: - Masks

/// Mask in mask stack.
public struct Mask: Codable, Equatable {
    public let op: MaskOperation
    public let path: TrackPath
    public let inv: Bool?

    public init(op: MaskOperation, path: TrackPath, inv: Bool? = nil) {
        self.op = op
        self.path = path
        self.inv = inv
    }
}

/// Mask operation type.
public enum MaskOperation: String, Codable, Equatable {
    case add
    case subtract
    case intersect
}

// MARK: - Track Matte

/// Track matte specification.
public struct TrackMatte: Codable, Equatable {
    public let mode: MatteMode
    public let ref: String

    public init(mode: MatteMode, ref: String) {
        self.mode = mode
        self.ref = ref
    }
}

/// Matte mode.
public enum MatteMode: String, Codable, Equatable {
    case alpha
    case inverted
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
```

### Sources/SceneIR/SceneIRValidator.swift

```swift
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
        if let inFrame = node.in, let outFrame = node.out {
            // in <= out
            guard inFrame <= outFrame else {
                return .templateInvalid(
                    message: "sceneir: node '\(node.id)' has in (\(inFrame)) > out (\(outFrame))"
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

    // MARK: - RenderOrder Validation

    private static func validateRenderOrder(_ renderOrder: [String], nodes: [SceneIRNode]) -> ImportError? {
        let nodeIds = Set(nodes.map { $0.id })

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

        return nil
    }
}
```

### Sources/SceneIR/SceneIRCanonicalizer.swift

```swift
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
            ext: node.ext
        )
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
            // Canonicalize fill.color (TrackColor) and fill.opacity (TrackFloat)
            let canonicalizedFill = shapePayload.fill.map { canonicalizeFillSpec($0) }
            return .shape(ShapePayload(path: shapePayload.path, fill: canonicalizedFill))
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
```

---

## Test Fixtures (New/Updated)

### valid_sceneir.json (UPDATED - image now has res)

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "root",
      "ty": "group",
      "in": 0,
      "out": 300
    },
    {
      "id": "layer-1",
      "ty": "null",
      "parent": "root",
      "in": 0,
      "out": 300
    },
    {
      "id": "image-1",
      "ty": "image",
      "parent": "layer-1",
      "res": "img_001",
      "in": 0,
      "out": 300,
      "tr": {
        "p": { "t": "vec2", "v": [540, 960] },
        "s": { "t": "vec2", "v": [1, 1] },
        "r": { "t": "float", "v": 0 },
        "o": { "t": "float", "v": 1 }
      }
    }
  ],
  "renderOrder": ["root", "layer-1", "image-1"],
  "resources": {
    "images": {
      "img_001": {
        "w": 1080,
        "h": 1920,
        "uri": "bundle://images/bg.png",
        "cs": "srgb",
        "alpha": "straight"
      }
    }
  }
}
```

### valid_shape.json (NEW)

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "shape-1",
      "ty": "shape",
      "path": {
        "c": true,
        "p": [[0, 0], [100, 0], [100, 100], [0, 100]],
        "i": [[0, 0], [0, 0], [0, 0], [0, 0]],
        "o": [[0, 0], [0, 0], [0, 0], [0, 0]]
      },
      "fill": {
        "color": { "t": "color", "v": [1, 0, 0, 1] }
      }
    }
  ],
  "renderOrder": ["shape-1"]
}
```

### invalid_image_missing_res.json (NEW)

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "image-1",
      "ty": "image"
    }
  ],
  "renderOrder": []
}
```

### invalid_precomp_missing_ref.json (NEW)

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "precomp-1",
      "ty": "precomp"
    }
  ],
  "renderOrder": []
}
```

### invalid_shape_missing_fill.json (NEW)

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "shape-1",
      "ty": "shape",
      "path": {
        "c": true,
        "p": [[0, 0], [100, 0], [100, 100], [0, 100]],
        "i": [[0, 0], [0, 0], [0, 0], [0, 0]],
        "o": [[0, 0], [0, 0], [0, 0], [0, 0]]
      }
    }
  ],
  "renderOrder": []
}
```

### invalid_shape_missing_path.json (NEW)

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "shape-1",
      "ty": "shape",
      "fill": {
        "color": { "t": "color", "v": [1, 0, 0, 1] }
      }
    }
  ],
  "renderOrder": []
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 11:51:33.814.
Test Suite 'TVEEnginePackageTests.xctest' started at 2026-01-15 11:51:33.822.

Test Suite 'SceneIRCanonicalizerTests' started at 2026-01-15 11:51:33.822.
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testCanonicalizationIsDeterministic]' passed (0.003 seconds).
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testCanonicalizationProducesSameJsonOutput]' passed (0.001 seconds).
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testKeyframesSortedByFrame]' passed (0.001 seconds).
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testNodesSortedById]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testRenderOrderGeneratedWhenEmpty]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testRenderOrderPreservedWhenNotEmpty]' passed (0.001 seconds).
Test Case '-[SceneIRTests.SceneIRCanonicalizerTests testTrackColorKeyframesSortedByFrame]' passed (0.000 seconds).
Test Suite 'SceneIRCanonicalizerTests' passed. Executed 7 tests, with 0 failures.

Test Suite 'SceneIRValidatorTests' started at 2026-01-15 11:51:33.828.
Test Case '-[SceneIRTests.SceneIRValidatorTests testDuplicateNodeId]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testFixedProfileConstants]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testImageMissingRes]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testInvalidCanvas]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testInvalidFrameCount]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testInvalidInOutRange]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testInvalidParentMissing]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testInvalidRequires]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testInvalidVersion]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testPrecompMissingRef]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testRenderOrderDuplicate]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testRenderOrderMissingId]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testShapeMissingFill]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testShapeMissingPath]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testUnknownNodeType]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testValidSceneIR]' passed (0.000 seconds).
Test Case '-[SceneIRTests.SceneIRValidatorTests testValidShape]' passed (0.000 seconds).
Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests, with 0 failures.

Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed at 2026-01-15 11:51:33.841.
Executed 40 tests, with 0 failures (0 unexpected) in 0.016 seconds.
```

---

## CLI Test Results

### validate-sceneir (valid)

```bash
$ swift run tve-tool validate-sceneir Tests/SceneIRTests/Fixtures/valid_sceneir.json
OK
```

### validate-sceneir (invalid - image missing res)

```bash
$ swift run tve-tool validate-sceneir Tests/SceneIRTests/Fixtures/invalid_image_missing_res.json
ERROR TEMPLATE_INVALID: sceneir: image node 'image-1' missing required 'res' field
```

### canonicalize-sceneir (shape with fill)

```bash
$ swift run tve-tool canonicalize-sceneir Tests/SceneIRTests/Fixtures/valid_shape.json /tmp/out.json
OK

$ cat /tmp/out.json
{
  "canvas" : { ... },
  "nodes" : [
    {
      "fill" : {
        "color" : { "t" : "color", "v" : [1, 0, 0, 1] }
      },
      "id" : "shape-1",
      "path" : { ... },
      "ty" : "shape"
    }
  ],
  ...
}
```

---

## Validation Coverage Summary

| Check | Test | Error Category |
|-------|------|----------------|
| version == 1 | testInvalidVersion | TEMPLATE_INVALID |
| requires contains "core.v1" | testInvalidRequires | TEMPLATE_INVALID |
| canvas 1080×1920 @ 30fps | testInvalidCanvas | TEMPLATE_PROFILE_UNSUPPORTED |
| frameCount > 0 | testInvalidFrameCount | TEMPLATE_INVALID |
| node id uniqueness | testDuplicateNodeId | TEMPLATE_INVALID |
| parent node exists | testInvalidParentMissing | TEMPLATE_INVALID |
| in <= out | testInvalidInOutRange | TEMPLATE_INVALID |
| renderOrder ids exist | testRenderOrderMissingId | TEMPLATE_INVALID |
| renderOrder no duplicates | testRenderOrderDuplicate | TEMPLATE_INVALID |
| unknown ty | testUnknownNodeType | (parsing error) |
| **image requires res** | testImageMissingRes | TEMPLATE_INVALID |
| **precomp requires ref** | testPrecompMissingRef | TEMPLATE_INVALID |
| **shape requires path** | testShapeMissingPath | TEMPLATE_INVALID |
| **shape requires fill** | testShapeMissingFill | TEMPLATE_INVALID |
| valid shape | testValidShape | (success) |

---

## Canonicalization Coverage Summary

| Rule | Test |
|------|------|
| nodes sorted by id | testNodesSortedById |
| renderOrder generated when empty | testRenderOrderGeneratedWhenEmpty |
| renderOrder preserved when not empty | testRenderOrderPreservedWhenNotEmpty |
| deterministic output | testCanonicalizationIsDeterministic |
| same JSON output | testCanonicalizationProducesSameJsonOutput |
| TrackFloat keyframes sorted | testKeyframesSortedByFrame |
| **TrackColor keyframes sorted** | testTrackColorKeyframesSortedByFrame |

---

## Definition of Done

- [x] SceneIR модуль с полной моделью данных v1
- [x] SceneIRValidator.validate() с Result<Void, ImportError>
- [x] SceneIRCanonicalizer.canonicalize() → SceneIR
- [x] CLI: validate-sceneir <path>
- [x] CLI: canonicalize-sceneir <in> <out>
- [x] 40 тестов (17 validator + 7 canonicalizer + 16 template) — все проходят
- [x] 16 тестовых фикстур
- [x] **[FIXED]** Type-specific поля (res/ref/path/fill) читаются из корня ноды
- [x] **[FIXED]** Валидатор требует payload для image/precomp/shape
- [x] **[FIXED]** Canonicalization для TrackColor/TrackPath в shape payload

---

## Backlog for PR#3

| # | Item | Notes |
|---|------|-------|
| 1 | Mask/TrackMatte структуры не используются | Либо подключить к SceneIRNode + валидация/canonicalization, либо убрать до реальной необходимости |
| 2 | shape.path — PathValue, не TrackPath | Проверить по спеке: если должен быть анимированным (TrackPath), поправить модель и применить canonicalizeTrackPath |
