# TVEEngine Technical Onboarding Document

**Project:** TVEEngine (Swift Package)
**Purpose:** Animation compilation pipeline — converts animation formats to SceneIR (Scene Intermediate Representation)
**Last Updated:** 2026-01-20
**PRs Covered:** PR#1 — PR#24 (23 PRs total, PR#14 skipped)

---

## Executive Summary

| Metric | Value |
|--------|-------|
| **Source Code** | ~6,597 lines (TVEEngine) |
| **Test Code** | ~3,534 lines |
| **DeviceSmokeApp** | ~2,265 lines |
| **Total** | **~12,396 lines** |
| **Unit Tests** | 150 |
| **Test Fixtures** | 83 JSON files |
| **Swift Modules** | 7 |
| **PRs Completed** | 23 |
| **Development Period** | 2026-01-14 — 2026-01-20 |

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [Code Statistics](#code-statistics)
3. [Module Reference](#module-reference)
4. [Complete API Reference](#complete-api-reference)
5. [Data Models](#data-models)
6. [Error Categories](#error-categories)
7. [Pipelines](#pipelines)
8. [Key Algorithms](#key-algorithms)
9. [Blockers & Challenges Solved](#blockers--challenges-solved)
10. [Test Fixtures](#test-fixtures)
11. [Data Flow Examples](#data-flow-examples)
12. [CLI Tool](#cli-tool)
13. [DeviceSmokeApp](#devicesmokeapp)
14. [File Structure](#file-structure)
15. [Development History](#development-history)
16. [PR-by-PR Implementation Details](#pr-by-pr-implementation-details)

---

## Architecture Overview

TVEEngine implements two animation import pipelines that converge on a unified output format:

```
┌─────────────────┐    ┌─────────────────────────────────────┐
│   Lottie JSON   │    │         Template Bundle              │
└────────┬────────┘    │  ┌───────────┐ ┌───────────────────┐│
         │             │  │ template  │ │ animations/*.json ││
    ┌────▼────┐        │  │   .json   │ │  images/*.png     ││
    │Validator│        │  └─────┬─────┘ └─────────┬─────────┘│
    └────┬────┘        └────────┼─────────────────┼──────────┘
         │                      │                 │
    ┌────▼────┐           ┌─────▼─────────────────▼─────┐
    │Compiler │           │   TemplateSmokeRunner       │
    └────┬────┘           │   ├─ decode                 │
         │                │   ├─ template_validate      │
         │                │   ├─ load_image (ImageIO)   │
         │                │   ├─ load_animation         │
         │                │   ├─ lottie_validate        │
         │                │   ├─ lottie_compile         │
         │                │   └─ compile (precomp embed)│
         │                └─────────────┬───────────────┘
         │                              │
         └──────────────┬───────────────┘
                        │
               ┌────────▼────────┐
               │     SceneIR     │
               │ (Unified Model) │
               └────────┬────────┘
                        │
               ┌────────▼────────┐
               │ SceneIRValidator│
               └────────┬────────┘
                        │
               ┌────────▼────────┐
               │  Canonicalizer  │
               └────────┬────────┘
                        │
              ┌─────────▼─────────────┐
              │ SceneIRUserContent    │
              │ Binder (runtime)      │
              │ ├─ applyImage()       │
              │ └─ sandbox://user/    │
              └─────────┬─────────────┘
                        │
              ┌─────────▼─────────────┐
              │    PreviewCanvas      │
              │ ├─ clipping           │
              │ ├─ transforms (Mat3)  │
              │ └─ ImageResolver      │
              └───────────────────────┘
```

### Design Principles

1. **Input agnostic:** SceneIR is the universal IR, not tied to source format
2. **Validation first:** Both input formats and output SceneIR are validated
3. **Canonicalization:** Output is normalized for deterministic JSON serialization
4. **Error categories:** Consistent error taxonomy across all stages
5. **No generics in Track types:** Explicit TrackFloat, TrackVec2, TrackColor, TrackPath
6. **Flat node structure:** Single SceneIRNode struct, no class hierarchy

---

## Code Statistics

### Lines of Code by Module

| Module | File | LOC | Purpose |
|--------|------|-----|---------|
| **CoreTypes** | ImportError.swift | ~80 | Error taxonomy (incl. RESOURCE_MISSING) |
| **TemplateSpec** | Template.swift | ~350 | Template model (incl. SceneResources.images) |
| | TemplateValidator.swift | ~180 | Template validation (durationFrames) |
| **SceneIR** | SceneIR.swift | ~900 | IR model (time field, NodeType.isRenderable) |
| | SceneIRValidator.swift | ~320 | IR validation (renderOrder checks) |
| | SceneIRCanonicalizer.swift | ~130 | Normalization |
| **LottieImport** | Lottie.swift | ~750 | Lottie model |
| | LottieValidator.swift | ~320 | Lottie validation |
| | LottieToSceneIRCompiler.swift | ~1050 | Compilation (animated mask, time) |
| | SmokeRunner.swift | ~250 | Test harness |
| **Importer** | TemplateToSceneIRCompiler.swift | ~550 | Template compilation (precomp embedding) |
| | SceneIRUserContentBinder.swift | ~180 | PR#22: User photo binding |
| | ImageInfo.swift | ~30 | PR#21: Image metadata |
| | TemplateSmokeRunner.swift | ~350 | PR#20: Template pipeline |
| **TVEToolCore** | CLIParser.swift | ~150 | Argument parsing |
| **tve-tool** | main.swift | ~100 | CLI entry point |
| **Total Sources** | | **~6,597** | |

### Test Code

| Test Target | Tests | LOC |
|-------------|-------|-----|
| TemplateValidatorTests | 16 | ~400 |
| TemplateToSceneIRCompilerTests | 23 | ~600 |
| SceneIRValidatorTests | 23 | ~500 |
| SceneIRCanonicalizerTests | 9 | ~200 |
| SceneIRDecodingTests | 4 | ~100 |
| LottieImportTests | 37 | ~800 |
| RealInputsSmokeTests | 4 | ~100 |
| TemplateRealInputsSmokeTests | 8 | ~200 |
| SceneIRUserContentBinderTests | 9 | ~300 |
| CLIParserTests | 11 | ~150 |
| **Total Tests** | **150** | **~3,534** |

### DeviceSmokeApp

| File | LOC | Purpose |
|------|-----|---------|
| ContentView.swift | ~300 | Test list UI (Lottie + Templates sections) |
| DetailView.swift | ~400 | Inspector/Preview/JSON tabs |
| TemplateDetailView.swift | ~350 | PR#21: Template inspection + PhotosPicker |
| PreviewCanvas.swift | ~450 | Canvas rendering (clipping, transforms) |
| Mat3.swift | ~120 | 2D affine transforms |
| ImageResolver.swift | ~150 | bundle:// + sandbox:// URI resolution |
| UserContentStorage.swift | ~200 | PR#22: Sandbox storage, orientation fix |
| DeviceSmokeAppApp.swift | ~20 | App entry |
| **Total** | **~2,265** | |

---

## Module Reference

### CoreTypes

**Path:** `Sources/CoreTypes/`

Central error type used across all modules.

```swift
public enum ImportError: Error, Equatable {
    case templateInvalid(message: String)         // SceneIR validation errors
    case templateProfileUnsupported(message: String) // Canvas profile mismatch
    case animationInvalid(message: String)        // Malformed JSON, missing required fields
    case lottieUnsupported(message: String)       // Forbidden Lottie features
    case resourceInvalid(message: String)         // Asset format issues
    case bindingInvalid(message: String)          // Template binding errors
    case compileFailed(message: String)           // Compilation errors

    var category: String  // Returns "TEMPLATE_INVALID", "ANIMATION_INVALID", etc.
    var message: String   // Returns error message
}
```

### TemplateSpec

**Path:** `Sources/TemplateSpec/`

Template JSON input model and validator.

**Key Types:**
- `Template` — Root template model
- `Scene` — Scene with mediaBlocks, background, animationConfigurations
- `MediaBlock` — Image block with slotRect, content.fit, z-order
- `AnimationBlock` — Animation block (Lottie reference)
- `FitMode` — `.contain` or `.cover`
- `SlotRect` — x, y, w, h coordinates

### SceneIR

**Path:** `Sources/SceneIR/`

Universal intermediate representation for animations (~800 lines).

### LottieImport

**Path:** `Sources/LottieImport/`

Lottie JSON input model, validator, and compiler (~1,920 lines total).

### Importer

**Path:** `Sources/Importer/`

Template to SceneIR compiler (~400 lines).

### TVEToolCore

**Path:** `Sources/TVEToolCore/`

CLI argument parser (~150 lines).

### tve-tool

**Path:** `Sources/tve-tool/`

CLI executable entry point (~100 lines).

---

## Complete API Reference

### Core Pipeline APIs

```swift
// Template Pipeline
TemplateValidator.validate(_ template: Template) -> Result<Void, ImportError>
TemplateToSceneIRCompiler.compile(_ template: Template) -> Result<SceneIR, ImportError>

// Lottie Pipeline
LottieValidator.validate(_ animation: LottieAnimation) -> Result<Void, ImportError>
LottieToSceneIRCompiler.compile(_ animation: LottieAnimation) -> Result<SceneIR, ImportError>

// SceneIR Processing
SceneIRValidator.validate(_ sceneIR: SceneIR) -> Result<Void, ImportError>
SceneIRCanonicalizer.canonicalize(_ sceneIR: SceneIR) -> SceneIR

// CLI
CLIParser.parse(_ arguments: [String]) -> Result<TVEToolCommand, ImportError>
```

### Smoke Testing APIs

```swift
public struct SmokeRunner {
    // Basic testing
    public static func runAll(
        manifestData: Data,
        loadFile: (String) -> Data?
    ) -> [TestResult]

    // Detailed testing (for Inspector)
    public static func runAllDetailed(
        manifestData: Data,
        loadFile: (String) -> Data?
    ) -> [DetailedResult]
}

public struct TestResult {
    let file: String
    let expected: String       // "PASS" or error category
    let stage: Stage           // Where pipeline stopped
    let errorCategory: String? // If failed
    let errorMessage: String?  // If failed
    let passed: Bool
    let actual: String         // "PASS" or actual error category
}

public struct DetailedResult {
    let testResult: TestResult
    let lottie: LottieAnimation?      // Decoded animation
    let sceneIR: SceneIR?             // Compiled SceneIR
    let sceneIRJson: String?          // Pretty-printed JSON
    let nodeIndex: [String: SceneIRNode] // Quick lookup by ID
}

public enum Stage: String {
    case decode, lottie_validate, compile, sceneir_validate, success
}
```

### Track Factory Methods

```swift
// Constant tracks
TrackFloat.constant(_ value: Float) -> TrackFloat
TrackVec2.constant(_ value: [Float]) -> TrackVec2
TrackColor.constant(_ value: [Float]) -> TrackColor

// Animated tracks (via init)
TrackFloat(t: "float", v: nil, k: [KeyframeFloat])
TrackVec2(t: "vec2", v: nil, k: [KeyframeVec2])
```

---

## Data Models

### SceneIR Model (Full)

```swift
public struct SceneIR: Codable, Equatable {
    public let version: Int                    // Always 1
    public let requires: [String]              // ["core.v1"]
    public let canvas: SceneIRCanvas
    public var nodes: [SceneIRNode]
    public var renderOrder: [String]
    public let resources: SceneIRResources?
}

public struct SceneIRCanvas: Codable, Equatable {
    public let width: Int
    public let height: Int
    public let fps: Int
    public let frameCount: Int
}

public struct SceneIRNode: Codable, Equatable {
    public let id: String
    public let ty: NodeType
    public let parent: String?
    public let name: String?
    public let tr: NodeTransform?
    public let `in`: Int?
    public let out: Int?
    public let start: Int?
    public let payload: NodePayload?
    public let masks: [Mask]?
    public let matte: TrackMatte?
    public let ext: [String: String]?
}

public enum NodeType: String, Codable {
    case group, null, image, shape, precomp
}

public enum NodePayload: Equatable {
    case image(ImagePayload)    // {res: "asset_id"}
    case precomp(PrecompPayload) // {ref: "precomp_id"}
    case shape(ShapePayload)    // {path: TrackPath, fill: FillSpec}
}

public struct NodeTransform: Codable, Equatable {
    public let p: TrackVec2?    // Position [x, y]
    public let r: TrackFloat?   // Rotation (radians)
    public let s: TrackVec2?    // Scale [sx, sy] (1.0 = 100%)
    public let a: TrackVec2?    // Anchor [ax, ay]
    public let o: TrackFloat?   // Opacity (0.0-1.0)
}
```

### Track Types (No Generics)

```swift
public struct TrackFloat: Codable, Equatable {
    public let t: String          // "float"
    public let v: Float?          // Constant value
    public var k: [KeyframeFloat]? // Keyframes
}

public struct TrackVec2: Codable, Equatable {
    public let t: String
    public let v: [Float]?
    public var k: [KeyframeVec2]?
}

public struct TrackColor: Codable, Equatable {
    public let t: String
    public let v: [Float]?        // [r, g, b, a]
    public var k: [KeyframeColor]?
}

public struct TrackPath: Codable, Equatable {
    public let t: String
    public let v: PathValue?
    public var k: [KeyframePath]?
}
```

### Keyframe Types

```swift
public struct KeyframeFloat: Codable, Equatable {
    public let f: Int            // Frame number
    public let v: Float          // Value at frame
    public let h: Bool?          // Hold (no interpolation)
    public let e: Easing?        // Bezier handles
}

public struct KeyframeVec2: Codable, Equatable {
    public let f: Int
    public let v: [Float]
    public let h: Bool?
    public let e: Easing?
}

public struct Easing: Codable, Equatable {
    public let `in`: [Float]     // [x, y] bezier in
    public let out: [Float]      // [x, y] bezier out
}
```

### Lottie Model (Key Types)

```swift
public struct LottieAnimation: Codable, Equatable {
    public let v: String?         // Version string
    public let fr: Float          // Frame rate (must be integer)
    public let ip: Float          // In point
    public let op: Float          // Out point
    public let w: Int             // Width
    public let h: Int             // Height
    public let nm: String?        // Name
    public let layers: [LottieLayer]
    public let assets: [LottieAsset]?
    public let markers: [LottieMarker]? // FORBIDDEN
}

public struct LottieLayer: Codable, Equatable {
    public let ty: LottieLayerType  // 0=precomp, 2=image, 3=null, 4=shape
    public let ind: Int?            // Index (REQUIRED)
    public let nm: String?
    public let ip: Float
    public let op: Float
    public let st: Float?           // Start time offset
    public let parent: Int?         // Parent layer index
    public let ks: LottieTransform?
    public let refId: String?       // Asset reference
    public let bm: Int?             // Blend mode (must be 0)
    public let tt: Int?             // Track matte type
    public let masksProperties: [LottieMask]?
    public let shapes: [LottieShapeItem]?
    // PR#12 decode-compat fields:
    public let ddd: Int?            // 3D layer flag (ignored)
    public let sr: Float?           // Time stretch
    public let ao: Int?             // Auto-orient
    public let hasMask: Bool?       // Has mask
    public let td: Int?             // Track matte definition
    public let ef: [LottieEffect]?  // Effects (ignored)
}

public enum LottieLayerType: Int, Codable {
    case precomp = 0
    case solid = 1    // Unsupported
    case image = 2
    case null = 3
    case shape = 4
    // 5-15 unsupported (text, audio, camera, etc.)
}
```

---

## Error Categories

| Category | Stage | Examples |
|----------|-------|----------|
| `ANIMATION_INVALID` | Lottie decode/validate | Non-integer fps, missing `layer.ind`, duplicate indices, empty vec2, missing mask shape data |
| `ANIMATION_MISSING` | Template load_animation | Lottie file not found in animations/ folder |
| `LOTTIE_UNSUPPORTED` | Lottie validate/compile | Markers, blend modes, skew, expressions, stroke/gradient, morph topology mismatch |
| `RESOURCE_MISSING` | Template load_image | Image file not found in images/ folder |
| `RESOURCE_INVALID` | Asset validation | Image missing dimensions, unsupported format, ImageIO decode failure |
| `TEMPLATE_INVALID` | SceneIR validation | Node out of range, missing node in renderOrder, missing res/ref, in >= out, precomp missing time |
| `TEMPLATE_PROFILE_UNSUPPORTED` | Canvas validation | Wrong dimensions/fps |
| `BINDING_INVALID` | Template compile / User binding | Invalid binding reference, missing config, missing slotW/slotH |
| `COMPILE_FAILED` | Any compiler | General compilation errors |

### Validation Rules by Category

**ANIMATION_INVALID:**
- `lottie: fps (\(fr)) must be integer` — fr must be whole number
- `lottie: layer.ind is required` — all layers need ind
- `lottie: duplicate layer.ind (\(ind))` — unique indices
- `lottie: vec2 value has no components` — empty arrays

**LOTTIE_UNSUPPORTED:**
- `lottie: markers are forbidden` — markers array present
- `lottie: blend mode (\(bm)) is forbidden` — bm != 0
- `lottie: skew transform is forbidden` — ks.sk present
- `lottie: expressions are forbidden` — x field in properties
- `lottie: animated shape path is not supported` — keyframed paths
- `lottie: animated mask path is not supported` — keyframed masks
- `lottie: layer type (\(ty)) is unsupported` — solid, text, audio, etc.

---

## Pipelines

### Lottie Pipeline (Primary)

```
Lottie JSON
    │
    ▼ JSONDecoder.decode(LottieAnimation.self)
    │  ├─ Fail: decode → ANIMATION_INVALID (malformed JSON)
    │
    ▼ LottieValidator.validate()
    │  ├─ Check fps is integer → ANIMATION_INVALID
    │  ├─ Check no markers → LOTTIE_UNSUPPORTED
    │  ├─ Check layer.ind required → ANIMATION_INVALID
    │  ├─ Check layer.ind unique → ANIMATION_INVALID
    │  ├─ Check blend mode = 0 → LOTTIE_UNSUPPORTED
    │  ├─ Check no skew → LOTTIE_UNSUPPORTED
    │  ├─ Check no expressions → LOTTIE_UNSUPPORTED
    │  └─ Check layer type supported → LOTTIE_UNSUPPORTED
    │
    ▼ LottieToSceneIRCompiler.compile()
    │  ├─ buildCanvas(): width, height, fps, frameCount
    │  ├─ Reverse layers (Lottie[0]=top → SceneIR last=front)
    │  ├─ compileLayer():
    │  │   ├─ id = "l_\(ind)"
    │  │   ├─ parent = "l_\(parent)" if parent exists
    │  │   ├─ in = layer.ip - anim.ip
    │  │   ├─ out = min(layer.op - anim.ip, frameCount)  ← PR#15 clamp
    │  │   ├─ start = layer.st - anim.ip (nil if absent)
    │  │   └─ buildTransform(): degrees→radians, percent→normalized
    │  ├─ buildMasks(): static paths only
    │  ├─ buildMatte(): tt → TrackMatte
    │  ├─ buildPayload(): image/precomp/shape
    │  ├─ buildResources(): images, precomps (recursive compile)
    │  └─ buildRenderOrder(): matte adjacency guarantee
    │
    ▼ SceneIRCanonicalizer.canonicalize()
    │  ├─ Sort nodes by id
    │  └─ Sort keyframes by frame in all tracks
    │
    ▼ SceneIRValidator.validate()
    │  ├─ version = 1 → TEMPLATE_INVALID
    │  ├─ requires contains "core.v1" → TEMPLATE_INVALID
    │  ├─ in/out within [0, frameCount] → TEMPLATE_INVALID
    │  ├─ All renderOrder ids exist → TEMPLATE_INVALID
    │  ├─ Parent references valid → TEMPLATE_INVALID
    │  ├─ image nodes have res → TEMPLATE_INVALID
    │  ├─ precomp nodes have ref → TEMPLATE_INVALID
    │  └─ shape nodes have path+fill → TEMPLATE_INVALID
    │
    ▼ SceneIR (output)
```

### Template Pipeline

```
Template JSON
    │
    ▼ JSONDecoder.decode(Template.self)
    │
    ▼ TemplateValidator.validate()
    │  ├─ Unique slot IDs
    │  ├─ Valid slotRect dimensions
    │  └─ Valid animationConfigurations
    │
    ▼ TemplateToSceneIRCompiler.compile()
    │  ├─ Build root group node
    │  ├─ Build mb_* null nodes for each MediaBlock
    │  │   └─ Position at slotRect center
    │  ├─ Build img_* image nodes as children
    │  │   ├─ Calculate scale by fit mode (contain/cover)
    │  │   ├─ Calculate anchor for alignment
    │  │   └─ ext = {slotW, slotH, animId}
    │  ├─ Build renderOrder by z-order
    │  └─ Build resources.images
    │
    ▼ SceneIRCanonicalizer.canonicalize()
    │
    ▼ SceneIRValidator.validate()
    │
    ▼ SceneIR (output)
```

---

## Key Algorithms

### 1. Fit Scale Calculation (PR#8)

```swift
// Given: slot dimensions, image dimensions
// Return: uniform scale factor

func calculateFitScale(slotW: Float, slotH: Float, imgW: Float, imgH: Float, fit: FitMode) -> Float {
    switch fit {
    case .contain:
        // Fit entire image inside slot (may have letterboxing)
        return min(slotW / imgW, slotH / imgH)
    case .cover:
        // Cover entire slot (may crop image)
        return max(slotW / imgW, slotH / imgH)
    }
}

// Example: slot 200×100, image 1000×1000
// contain: min(0.2, 0.1) = 0.1 (image is 100×100)
// cover:   max(0.2, 0.1) = 0.2 (image is 200×200)
```

### 2. Vec3 → Vec2 Normalization (PR#11)

```swift
// Bodymovin may export 3D positions [x, y, z]
// SceneIR only supports 2D, drop Z component

func normalizeVec2(_ arr: [Float]) -> Result<[Float], ImportError> {
    if arr.count >= 2 {
        return .success([arr[0], arr[1]])  // Drop z and extra
    } else if arr.count == 1 {
        return .success([arr[0], arr[0]])  // Single value → [v, v]
    } else {
        return .failure(.animationInvalid(
            message: "lottie: vec2 value has no components"
        ))
    }
}
```

### 3. RenderOrder with Matte Adjacency (PR#10)

```swift
// Track mattes require matte layer immediately before base layer
// Lottie: [matte, base, ...] where base.tt references matte above

func buildRenderOrder(layers: [LottieLayer]) -> [String] {
    var renderOrder: [String] = []
    var added = Set<String>()

    for layer in layers.reversed() {  // Bottom to top
        let nodeId = "l_\(layer.ind!)"

        // If layer has track matte (tt != 0)
        if let tt = layer.tt, tt != 0 {
            // Find matte layer (previous in Lottie order)
            let matteNodeId = findMatteNodeId(for: layer)
            if !added.contains(matteNodeId) {
                renderOrder.append(matteNodeId)
                added.insert(matteNodeId)
            }
        }

        // Add current layer if renderable
        if isRenderable(layer) && !added.contains(nodeId) {
            renderOrder.append(nodeId)
            added.insert(nodeId)
        }
    }
    return renderOrder
}
```

### 4. Transform Composition (PR#16/17)

```swift
// World transform for a node with parent chain
// Order: parent * translate(p) * rotate(r) * scale(s) * translate(-a)

func computeWorldTransform(node: SceneIRNode, nodes: [String: SceneIRNode]) -> Mat3 {
    // Get parent transform
    var world = Mat3.identity
    if let parentId = node.parent, let parent = nodes[parentId] {
        world = computeWorldTransform(node: parent, nodes: nodes)
    }

    // Apply local transform
    if let tr = node.tr {
        let p = tr.p?.v ?? [0, 0]
        let r = tr.r?.v ?? 0
        let s = tr.s?.v ?? [1, 1]
        let a = tr.a?.v ?? [0, 0]

        world = world
            * Mat3.translate(x: CGFloat(p[0]), y: CGFloat(p[1]))
            * Mat3.rotate(CGFloat(r))
            * Mat3.scale(x: CGFloat(s[0]), y: CGFloat(s[1]))
            * Mat3.translate(x: -CGFloat(a[0]), y: -CGFloat(a[1]))
    }

    return world
}
```

### 5. Layer Out Clamp (PR#15)

```swift
// Lottie allows layer.op > animation.op (show until timeline end)
// SceneIR requires out <= frameCount

let frameCount = Int(animation.op - animation.ip)
let rawOut = Int(layer.op - animation.ip)
let outFrame = min(max(rawOut, 0), frameCount)  // Clamp to [0, frameCount]

// Validate non-positive duration after clamp
if outFrame <= inFrame {
    return .failure(.animationInvalid(
        message: "layer has non-positive duration after out clamp"
    ))
}
```

---

## Blockers & Challenges Solved

### PR#2: NodePayload Decoding

**Problem:** NodePayload was decoded from nested `payload` object, but spec requires type-specific fields (`res`, `ref`, `path`, `fill`) in node root.

**Solution:** Custom `init(from:)` in SceneIRNode reads type-specific fields based on `ty`:
```swift
switch ty {
case .image:
    if let res = try container.decodeIfPresent(String.self, forKey: .res) {
        payload = .image(ImagePayload(res: res))
    }
// ...
}
```

### PR#10: Multiple Critical Issues

**Blocker 1:** parent reference using wrong id format
- Before: `node.parent = String(layer.parent)`
- After: `node.parent = "l_\(parent)"`

**Blocker 2:** start always 0, should be nil when st absent
- Before: `start = Int(layer.st ?? 0 - animation.ip)`
- After: `start = layer.st.map { Int($0 - animation.ip) }`

**Blocker 3:** Track matte renderOrder adjacency not guaranteed
- Solution: buildRenderOrder() ensures matte immediately precedes base

**Blocker 4:** Animated shape paths silently nil
- Before: Return nil for animated paths
- After: Return LOTTIE_UNSUPPORTED error

### PR#11: Bodymovin 3D Coordinates

**Problem:** Bodymovin exports positions as [x, y, z], SceneIR expects [x, y]

**Solution:** `normalizeVec2()` function drops Z component, handles edge cases:
- `[x, y, z]` → `[x, y]`
- `[x]` → `[x, x]`
- `[]` → ANIMATION_INVALID error

### PR#12: Real Lottie File Decode Failures

**Problem:** Real Lottie files from After Effects have undocumented fields that cause decode failures.

**Solution:** Added decode-compat fields to LottieLayer:
- `ddd: Int?` — 3D layer flag
- `sr: Float?` — Time stretch
- `ao: Int?` — Auto-orient
- `hasMask: Bool?` — Has mask
- `td: Int?` — Track matte definition
- `ef: [LottieEffect]?` — Effects array

### PR#15: Layer Out > Animation Out

**Problem:** real_4.json has layers with `op` exceeding animation `op`, causing SceneIR validation to fail with "out of range".

**Solution:** Clamp layer out to frameCount:
```swift
let outFrame = min(max(rawOut, 0), frameCount)
```

### PR#17: Precomp Size 0×0

**Problem:** Precomps compiled with 0×0 size because asset.w/h wasn't being read.

**Solution:** Use asset dimensions for nested animation:
```swift
let nestedAnimation = LottieAnimation(
    w: asset.w ?? animation.w,
    h: asset.h ?? animation.h,
    // ...
)
```

---

## Test Fixtures

### Test Fixture Categories

| Category | Count | Location | Purpose |
|----------|-------|----------|---------|
| Template Valid | 8 | ImporterTests/Fixtures/ | Valid template scenarios |
| Template Invalid | 4 | ImporterTests/Fixtures/ | Validation error cases |
| SceneIR Valid | 4 | SceneIRTests/Fixtures/ | Valid SceneIR scenarios |
| SceneIR Invalid | 12 | SceneIRTests/Fixtures/ | Validation error cases |
| Lottie Valid | 14 | LottieImportTests/Fixtures/ | Valid Lottie scenarios |
| Lottie Invalid | 10 | LottieImportTests/Fixtures/ | Validation error cases |
| RealInputs | 6 | LottieImportTests/RealInputs/ | Production Lottie files |
| **Total** | **58** | | |

### Key Test Fixtures

**minimal_pass.json** — Minimal valid Lottie:
```json
{
  "v": "5.7.4",
  "fr": 30,
  "ip": 0,
  "op": 60,
  "w": 1080,
  "h": 1920,
  "layers": [
    {
      "ty": 3,
      "ind": 1,
      "nm": "Null",
      "ip": 0,
      "op": 60
    }
  ]
}
```

**invalid_fps_float.json** — Non-integer fps:
```json
{
  "fr": 29.97,  // INVALID: must be integer
  // ...
}
```

**lottie_with_markers.json** — Forbidden markers:
```json
{
  "markers": [{"cm": "start", "tm": 0}],  // FORBIDDEN
  // ...
}
```

**template_fit_contain.json** — Contain scaling:
```json
{
  "mediaBlocks": [{
    "slotRect": {"w": 200, "h": 100},
    "content": {"fit": "contain"}  // scale = min(200/1000, 100/1000) = 0.1
  }]
}
```

---

## Data Flow Examples

### Example 1: Minimal Lottie → SceneIR

**Input (Lottie):**
```json
{
  "fr": 30,
  "ip": 0,
  "op": 90,
  "w": 1080,
  "h": 1920,
  "layers": [
    {"ty": 3, "ind": 1, "ip": 0, "op": 90, "ks": {
      "p": {"a": 0, "k": [540, 960]},
      "s": {"a": 0, "k": [100, 100]},
      "r": {"a": 0, "k": 0}
    }}
  ]
}
```

**Output (SceneIR):**
```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {"width": 1080, "height": 1920, "fps": 30, "frameCount": 90},
  "nodes": [{
    "id": "l_1",
    "ty": "null",
    "in": 0,
    "out": 90,
    "tr": {
      "p": {"t": "vec2", "v": [540, 960]},
      "s": {"t": "vec2", "v": [1, 1]},
      "r": {"t": "float", "v": 0}
    }
  }],
  "renderOrder": []
}
```

**Key Transformations:**
- `layer.ind: 1` → `node.id: "l_1"`
- `ks.s: [100, 100]` → `tr.s: [1, 1]` (percent → normalized)
- `ks.r: 0` (degrees) → `tr.r: 0` (radians)
- Null layer not in renderOrder (not renderable)

### Example 2: Image Layer with Matte

**Input (Lottie):**
```json
{
  "layers": [
    {"ty": 4, "ind": 1, "nm": "Matte Shape", "ip": 0, "op": 60},
    {"ty": 2, "ind": 2, "nm": "Photo", "ip": 0, "op": 60, "tt": 1, "refId": "img_0"}
  ],
  "assets": [{"id": "img_0", "w": 500, "h": 500, "u": "images/", "p": "photo.png"}]
}
```

**Output (SceneIR):**
```json
{
  "nodes": [
    {"id": "l_1", "ty": "shape", ...},
    {"id": "l_2", "ty": "image", "res": "img_0", "matte": {"mode": "alpha", "ref": "l_1"}}
  ],
  "renderOrder": ["l_1", "l_2"],
  "resources": {
    "images": {
      "img_0": {"w": 500, "h": 500, "uri": "bundle://images/photo.png", "cs": "srgb", "alpha": "straight"}
    }
  }
}
```

**Key Points:**
- Matte layer (l_1) immediately precedes base layer (l_2) in renderOrder
- `tt: 1` → `matte.mode: "alpha"`
- `asset.u + asset.p` → `uri: "bundle://images/photo.png"`

---

## CLI Tool

### Commands

```bash
# Template Pipeline
tve-tool validate <template.json>
tve-tool compile <template.json> <output.json>

# Lottie Pipeline
tve-tool validate-lottie <animation.json>
tve-tool compile-lottie <animation.json> <output.json>

# Help
tve-tool help
```

### Exit Codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | Error (message on stderr) |

### Error Output Format

```
ERROR <CATEGORY>: <message>
```

Example:
```bash
$ tve-tool validate-lottie invalid.json
ERROR ANIMATION_INVALID: lottie: fps (29.97) must be integer
```

---

## DeviceSmokeApp

iOS app for on-device testing and SceneIR inspection.

### Features

1. **Smoke Test Runner** — Run manifest-based tests, see PASS/FAIL
2. **SceneIR Inspector** — Node tree, properties, render order
3. **Static Preview** — Canvas rendering with transforms
4. **JSON Viewer** — Pretty-printed SceneIR output

### Key Components

| File | LOC | Purpose |
|------|-----|---------|
| ContentView.swift | ~200 | Test list with NavigationStack |
| DetailView.swift | ~350 | Inspector/Preview/JSON tabs |
| PreviewCanvas.swift | ~250 | SwiftUI Canvas with world transforms |
| Mat3.swift | ~105 | 2D affine transform matrix |
| ImageResolver.swift | ~100 | bundle:// URI resolution |

### Mat3 Implementation

```swift
struct Mat3 {
    var a, b, tx: CGFloat  // Row 1: [a, b, tx]
    var c, d, ty: CGFloat  // Row 2: [c, d, ty]
    // Row 3: [0, 0, 1] implicit

    static let identity = Mat3(a: 1, b: 0, tx: 0, c: 0, d: 1, ty: 0)

    static func translate(x: CGFloat, y: CGFloat) -> Mat3
    static func scale(x: CGFloat, y: CGFloat) -> Mat3
    static func rotate(_ radians: CGFloat) -> Mat3

    func multiply(_ other: Mat3) -> Mat3
    func transform(point: CGPoint) -> CGPoint
}
```

### Image Loading Flow

```
bundle://images/test.png
    ↓
ImageResolver.resolveImage(uri:)
    ↓
Parse path: "images/test.png"
    ↓
Bundle.main.url(forResource: "test", withExtension: "png",
                subdirectory: "RealInputs/images")
    ↓
UIImage(contentsOfFile:).cgImage
    ↓
Cache by URI
```

---

## File Structure

```
animi/
├── animi.xcodeproj/                    # Xcode project
├── TVEEngine/                          # Swift Package (5,275 LOC)
│   ├── Package.swift
│   ├── Sources/
│   │   ├── CoreTypes/
│   │   │   └── ImportError.swift       # 60 LOC
│   │   ├── TemplateSpec/
│   │   │   ├── Template.swift          # 300 LOC
│   │   │   └── TemplateValidator.swift # 150 LOC
│   │   ├── SceneIR/
│   │   │   ├── SceneIR.swift           # 800 LOC (full model)
│   │   │   ├── SceneIRValidator.swift  # 250 LOC
│   │   │   └── SceneIRCanonicalizer.swift # 130 LOC
│   │   ├── LottieImport/
│   │   │   ├── Lottie.swift            # 700 LOC
│   │   │   ├── LottieValidator.swift   # 300 LOC
│   │   │   ├── LottieToSceneIRCompiler.swift # 920 LOC
│   │   │   └── Smoke/
│   │   │       └── SmokeRunner.swift   # 200 LOC
│   │   ├── Importer/
│   │   │   └── TemplateToSceneIRCompiler.swift # 400 LOC
│   │   ├── TVEToolCore/
│   │   │   └── CLIParser.swift         # 150 LOC
│   │   └── tve-tool/
│   │       └── main.swift              # 100 LOC
│   └── Tests/                          # 2,357 LOC, 114 tests
│       ├── TemplateSpecTests/          # 16 tests
│       ├── SceneIRTests/               # 30 tests
│       │   └── Fixtures/               # 16 JSON files
│       ├── LottieImportTests/          # 32 tests
│       │   ├── Fixtures/               # 24 JSON files
│       │   └── RealInputs/             # 6 JSON files + images
│       ├── ImporterTests/              # 20 tests
│       │   └── Fixtures/               # 12 JSON files
│       └── TVEToolCoreTests/           # 11 tests
├── DeviceSmokeApp/                     # 1,061 LOC
│   ├── DeviceSmokeAppApp.swift         # Entry point
│   ├── ContentView.swift               # Test list
│   ├── DetailView.swift                # Inspector/Preview/JSON
│   ├── PreviewCanvas.swift             # Canvas rendering
│   ├── Mat3.swift                      # 2D transforms
│   ├── ImageResolver.swift             # bundle:// resolution
│   └── RealInputs/                     # Test files + images
└── PR/                                 # 16 PR documents
    ├── PR#1.md ... PR#17.md
```

---

## Development History

### Phase 1: Foundation (PR#1-5)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#1 | 01-14 | Bootstrap | ~600 | 16 | TemplateSpec model, validator, CLI skeleton |
| PR#2 | 01-15 | SceneIR v1 | ~1,000 | 40 (+24) | SceneIR model, validator, canonicalizer |
| PR#3 | 01-15 | Template→SceneIR | ~300 | 47 (+7) | Skeleton compiler |
| PR#4 | 01-15 | animId + TrackPath | ~150 | 50 (+3) | Extension field, shape path track |
| PR#5 | 01-15 | CLI Strict Parsing | ~200 | 61 (+11) | TVEToolCore module, argument parser |

### Phase 2: Template Pipeline (PR#6-9)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#6 | 01-15 | Error Categories | ~50 | 64 (+3) | BINDING_INVALID category |
| PR#7 | 01-15 | Image Nodes | ~150 | 67 (+3) | MediaBlock→image, ImagePayload |
| PR#8 | 01-15 | Image Scaling | ~100 | 70 (+3) | Fit/cover/contain calculation |
| PR#9 | 01-15 | Anchor Placement | ~80 | 73 (+3) | Local anchor for img_* |

### Phase 3: Lottie Import (PR#10-15)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#10 | 01-16 | Lottie Import | ~2,000 | 103 (+30) | Full Lottie model, validator, compiler |
| PR#11 | 01-16 | Vec3→Vec2 | ~50 | 106 (+3) | Bodymovin 3D normalization |
| PR#12 | 01-16 | Decode-Compat | ~100 | 109 (+3) | Real Lottie fields, SmokeRunner |
| PR#13 | 01-17 | DeviceSmokeApp | ~400 | 109 | iOS Xcode target |
| PR#15 | 01-17 | Out Clamp | ~30 | 111 (+2) | Layer out clamped to frameCount |

### Phase 4: Inspector & Preview (PR#16-17)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#16 | 01-17 | Inspector + Preview | ~600 | 114 (+3) | DetailedResult, Mat3, PreviewCanvas |
| PR#17 | 01-18 | Real Images | ~200 | 114 | ImageResolver, transform rendering |

### Phase 5: SceneIR Spec v1 Compliance (PR#18-19)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#18 | 01-19 | SceneIR Spec v1 Fixes | ~300 | 120 (+6) | time field for precomp, animated mask path, in>=out forbidden |
| PR#19 | 01-19 | Mask Path Frame Clamp | ~150 | 124 (+4) | Frame clamp [0, frameCount], dedup "last wins" |

### Phase 6: Template Bundle Pipeline (PR#20-21)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#20 | 01-19 | Template SmokeRunner | ~500 | 131 (+7) | TemplateSmokeRunner, precomp embedding, durationFrames contract |
| PR#21 | 01-19 | Template Bundles + Images | ~400 | 138 (+7) | images/ resolver, ImageIO validation, RealTemplates/ |

### Phase 7: Runtime User Content (PR#22-24)

| PR | Date | Task | LOC Added | Tests | Key Deliverables |
|----|------|------|-----------|-------|------------------|
| PR#22 | 01-19 | User Photo Binding | ~700 | 150 (+12) | SceneIRUserContentBinder, UserContentStorage, PhotosPicker |
| PR#23 | 01-19 | Transform Unit Fix | ~100 | 150 | Global canvasScale at root, Swift Testing |
| PR#24 | 01-19 | MediaBlock Clipping | ~200 | 150 | Slot clipping, cornerRadius best-effort |

### Test Count Progression

```
PR#1:  16 ████
PR#2:  40 ██████████
PR#3:  47 ████████████
PR#4:  50 █████████████
PR#5:  61 ████████████████
PR#6:  64 █████████████████
PR#7:  67 █████████████████
PR#8:  70 ██████████████████
PR#9:  73 ███████████████████
PR#10: 103 ███████████████████████████
PR#11: 106 ████████████████████████████
PR#12: 109 ████████████████████████████
PR#15: 111 █████████████████████████████
PR#16: 114 █████████████████████████████
PR#18: 120 ██████████████████████████████
PR#19: 124 ███████████████████████████████
PR#20: 131 █████████████████████████████████
PR#21: 138 ███████████████████████████████████
PR#22: 150 ██████████████████████████████████████
```

---

## PR-by-PR Implementation Details

### PR#1: Bootstrap (2026-01-14)

**Task:** Project bootstrap с TemplateSpec validation и CLI

**Deliverables:**
- TemplateSpec module with Template, Scene, MediaBlock, AnimationBlock models
- TemplateValidator with 16 validation rules
- CLI skeleton (tve-tool)
- 16 unit tests

**Key Code:**
```swift
public enum TemplateValidator {
    public static func validate(_ template: Template) -> Result<Void, ImportError> {
        // Check schemaVersion
        guard template.schemaVersion == 1 else {
            return .failure(.templateInvalid(message: "unsupported schemaVersion"))
        }
        // Check unique slot IDs
        // Check valid slotRect dimensions (w > 0, h > 0)
        // Check animationConfigurations reference valid slots
    }
}
```

---

### PR#2: SceneIR v1 (2026-01-15)

**Task:** SceneIR model + validator + canonicalizer

**Deliverables:**
- SceneIR model (~800 lines): SceneIR, SceneIRCanvas, SceneIRNode, NodeType, NodePayload
- Track types: TrackFloat, TrackVec2, TrackColor, TrackPath (no generics)
- Keyframe types: KeyframeFloat, KeyframeVec2, etc.
- SceneIRValidator (17 validation rules)
- SceneIRCanonicalizer (sort nodes by id, keyframes by frame)
- 24 new tests (40 total)

**Key Code — NodePayload decoding (Blocker solved):**
```swift
// Custom decoding: payload fields in node root, not nested
public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    // ...
    switch ty {
    case .image:
        if let res = try container.decodeIfPresent(String.self, forKey: .res) {
            payload = .image(ImagePayload(res: res))
        }
    case .precomp:
        if let ref = try container.decodeIfPresent(String.self, forKey: .ref) {
            payload = .precomp(PrecompPayload(ref: ref))
        }
    // ...
    }
}
```

---

### PR#3: Template→SceneIR Skeleton (2026-01-15)

**Task:** Skeleton compiler Template → SceneIR

**Deliverables:**
- TemplateToSceneIRCompiler with basic structure
- Root group node generation
- MediaBlock → null node (mb_*) placeholder
- 7 new tests (47 total)

**Key Code:**
```swift
public static func compile(_ template: Template) -> Result<SceneIR, ImportError> {
    // Validate first
    if case .failure(let error) = TemplateValidator.validate(template) {
        return .failure(error)
    }

    let canvas = SceneIRCanvas(
        width: template.scene.canvas.width,
        height: template.scene.canvas.height,
        fps: template.scene.canvas.fps,
        frameCount: template.scene.canvas.frameCount
    )

    var nodes: [SceneIRNode] = []
    // Build root group
    nodes.append(SceneIRNode(id: "root", ty: .group, ...))
    // Build mb_* nodes for each MediaBlock
    for block in template.scene.mediaBlocks {
        nodes.append(buildMediaBlockNode(block))
    }

    return .success(SceneIR(version: 1, requires: ["core.v1"], canvas: canvas, nodes: nodes, renderOrder: []))
}
```

---

### PR#4: animId + TrackPath (2026-01-15)

**Task:** Extension field animId + ShapePayload.path → TrackPath

**Deliverables:**
- NodeExtension (ext field) for custom data like animId
- TrackPath type for shape paths
- ShapePayload with path + fill
- 3 new tests (50 total)

**Key Code:**
```swift
public struct SceneIRNode {
    // ...
    public let ext: [String: String]?  // Extension fields
}

public struct TrackPath: Codable, Equatable {
    public let t: String  // "path"
    public let v: PathValue?
    public var k: [KeyframePath]?
}

public struct ShapePayload: Codable, Equatable {
    public let path: TrackPath
    public let fill: FillSpec
}
```

---

### PR#5: CLI Strict Parsing (2026-01-15)

**Task:** TVEToolCore module + strict CLI argument parser

**Deliverables:**
- TVEToolCore module (separate from tve-tool)
- CLIParser with strict argument validation
- Error messages for unknown commands/arguments
- 11 new tests (61 total)

**Key Code:**
```swift
public enum TVEToolCommand {
    case validate(path: String)
    case compile(inputPath: String, outputPath: String)
    case validateLottie(path: String)
    case compileLottie(inputPath: String, outputPath: String)
    case help
}

public enum CLIParser {
    public static func parse(_ arguments: [String]) -> Result<TVEToolCommand, ImportError> {
        guard arguments.count >= 2 else {
            return .failure(.compileFailed(message: "usage: tve-tool <command> [args]"))
        }

        let command = arguments[1]
        switch command {
        case "validate":
            guard arguments.count == 3 else { return .failure(...) }
            return .success(.validate(path: arguments[2]))
        case "compile":
            guard arguments.count == 4 else { return .failure(...) }
            return .success(.compile(inputPath: arguments[2], outputPath: arguments[3]))
        // ...
        default:
            return .failure(.compileFailed(message: "unknown command: \(command)"))
        }
    }
}
```

---

### PR#6: Error Categories (2026-01-15)

**Task:** BINDING_INVALID error category compliance

**Deliverables:**
- ImportError.bindingInvalid case
- Template binding validation
- 3 new tests (64 total)

**Key Code:**
```swift
public enum ImportError: Error, Equatable {
    case templateInvalid(message: String)
    case animationInvalid(message: String)
    case lottieUnsupported(message: String)
    case resourceInvalid(message: String)
    case bindingInvalid(message: String)  // NEW
    case compileFailed(message: String)

    public var category: String {
        switch self {
        case .bindingInvalid: return "BINDING_INVALID"
        // ...
        }
    }
}
```

---

### PR#7: Image Nodes (2026-01-15)

**Task:** MediaBlock → image nodes с ImagePayload

**Deliverables:**
- img_* nodes as children of mb_* nodes
- ImagePayload with res field
- resources.images population
- 3 new tests (67 total)

**Key Code:**
```swift
private static func buildImageNode(block: MediaBlock, frameCount: Int) -> SceneIRNode {
    let nodeId = "img_\(block.id)"
    let parentId = "mb_\(block.id)"

    return SceneIRNode(
        id: nodeId,
        ty: .image,
        parent: parentId,
        tr: NodeTransform(
            p: TrackVec2.constant([0, 0]),
            s: TrackVec2.constant([1, 1]),
            r: TrackFloat.constant(0),
            o: TrackFloat.constant(1)
        ),
        in: 0,
        out: frameCount,
        payload: .image(ImagePayload(res: "img_\(block.id)"))
    )
}
```

---

### PR#8: Fit Scale Calculation (2026-01-15)

**Task:** Fit/cover/contain scale calculation for images

**Deliverables:**
- calculateFitScale() function
- FitMode enum (.contain, .cover)
- Scale applied to img_* nodes
- 3 new tests (70 total)

**Key Code:**
```swift
private static func calculateFitScale(
    slotW: Float, slotH: Float,
    imgW: Float, imgH: Float,
    fit: FitMode
) -> Float {
    switch fit {
    case .contain:
        // Fit entire image inside slot (letterboxing)
        return min(slotW / imgW, slotH / imgH)
    case .cover:
        // Cover entire slot (cropping)
        return max(slotW / imgW, slotH / imgH)
    }
}

// Example: slot 200×100, image 1000×1000
// contain: min(0.2, 0.1) = 0.1 → 100×100 image
// cover:   max(0.2, 0.1) = 0.2 → 200×200 image
```

---

### PR#9: Anchor Placement (2026-01-15)

**Task:** Local anchor for img_* nodes based on alignment

**Deliverables:**
- Anchor calculation for image alignment
- ext fields (slotW, slotH) for runtime
- 3 new tests (73 total)

**Key Code:**
```swift
private static func calculateAnchor(
    imgW: Float, imgH: Float,
    alignment: Alignment
) -> [Float] {
    let ax: Float
    let ay: Float

    switch alignment.horizontal {
    case .left:   ax = 0
    case .center: ax = imgW / 2
    case .right:  ax = imgW
    }

    switch alignment.vertical {
    case .top:    ay = 0
    case .center: ay = imgH / 2
    case .bottom: ay = imgH
    }

    return [ax, ay]
}
```

---

### PR#10: Lottie Import (2026-01-16)

**Task:** Full Lottie → SceneIR pipeline

**Largest PR (~2,000 LOC):**
- Lottie.swift: 700 lines (LottieAnimation, LottieLayer, LottieTransform, etc.)
- LottieValidator.swift: 300 lines
- LottieToSceneIRCompiler.swift: 920 lines
- 30 new tests (103 total)

**Key Validation Rules:**
```swift
// FPS must be integer
guard floor(animation.fr) == animation.fr else {
    return .failure(.animationInvalid(message: "lottie: fps (\(animation.fr)) must be integer"))
}

// layer.ind is required
for layer in animation.layers {
    guard layer.ind != nil else {
        return .failure(.animationInvalid(message: "lottie: layer.ind is required"))
    }
}

// No markers
guard animation.markers == nil || animation.markers!.isEmpty else {
    return .failure(.lottieUnsupported(message: "lottie: markers are forbidden"))
}

// Blend mode must be 0
if let bm = layer.bm, bm != 0 {
    return .failure(.lottieUnsupported(message: "lottie: blend mode (\(bm)) is forbidden"))
}
```

**Key Compilation — Layer → Node:**
```swift
private static func compileLayer(_ layer: LottieLayer, animation: LottieAnimation) -> Result<SceneIRNode, ImportError> {
    let nodeId = "l_\(layer.ind!)"
    let parentId = layer.parent.map { "l_\($0)" }

    let inFrame = Int(layer.ip - animation.ip)
    let outFrame = Int(layer.op - animation.ip)
    let start = layer.st.map { Int($0 - animation.ip) }  // nil if st absent

    let transform = buildTransform(layer.ks, animation: animation)

    return .success(SceneIRNode(
        id: nodeId,
        ty: mapLayerType(layer.ty),
        parent: parentId,
        name: layer.nm,
        tr: transform,
        in: inFrame,
        out: outFrame,
        start: start,
        payload: buildPayload(layer),
        masks: buildMasks(layer.masksProperties),
        matte: buildMatte(layer.tt)
    ))
}
```

**Key Compilation — Transform (degrees→radians, percent→normalized):**
```swift
private static func buildTransform(_ ks: LottieTransform?, animation: LottieAnimation) -> NodeTransform? {
    guard let ks = ks else { return nil }

    return NodeTransform(
        p: buildTrackVec2(ks.p),          // Position [x, y]
        r: buildTrackFloat(ks.r, convert: { $0 * .pi / 180 }),  // degrees → radians
        s: buildTrackVec2(ks.s, convert: { $0 / 100 }),         // percent → normalized
        a: buildTrackVec2(ks.a),          // Anchor [ax, ay]
        o: buildTrackFloat(ks.o, convert: { $0 / 100 })         // 0-100 → 0-1
    )
}
```

**Key Compilation — RenderOrder with matte adjacency:**
```swift
private static func buildRenderOrder(layers: [LottieLayer]) -> [String] {
    var renderOrder: [String] = []
    var added = Set<String>()

    for layer in layers.reversed() {  // Lottie[0] = top → reverse
        let nodeId = "l_\(layer.ind!)"

        // If layer has track matte, add matte layer first
        if let tt = layer.tt, tt != 0 {
            // Find matte layer (previous in Lottie array)
            if let matteInd = findMatteLayerInd(for: layer, in: layers) {
                let matteId = "l_\(matteInd)"
                if !added.contains(matteId) {
                    renderOrder.append(matteId)
                    added.insert(matteId)
                }
            }
        }

        // Add current layer
        if isRenderable(layer) && !added.contains(nodeId) {
            renderOrder.append(nodeId)
            added.insert(nodeId)
        }
    }
    return renderOrder
}
```

---

### PR#11: Vec3→Vec2 Normalization (2026-01-16)

**Task:** Handle Bodymovin 3D position arrays [x, y, z]

**Deliverables:**
- normalizeVec2() function drops Z component
- Error on empty arrays
- 3 new tests (106 total)

**Key Code:**
```swift
private static func normalizeVec2(_ arr: [Float]) -> Result<[Float], ImportError> {
    if arr.count >= 2 {
        return .success([arr[0], arr[1]])  // Drop z and any extra
    } else if arr.count == 1 {
        return .success([arr[0], arr[0]])  // Single value → [v, v]
    } else {
        return .failure(.animationInvalid(
            message: "lottie: vec2 value has no components"
        ))
    }
}

// Usage in buildTrackVec2:
if let k = prop.k, case .array(let arr) = k {
    let normalized = try normalizeVec2(arr).get()
    return TrackVec2.constant(normalized)
}
```

---

### PR#12: Decode-Compat + SmokeRunner (2026-01-16)

**Task:** Real Lottie decode support + pipeline test runner

**Deliverables:**
- 20+ decode-compat fields in Lottie model (ddd, sr, ao, hasMask, td, ef, etc.)
- JSONValue enum for arbitrary JSON
- LottieShapePropertyOrInt for polymorphic `r` field
- SmokeRunner for full pipeline testing
- RealInputs/ folder with manifest.json
- 3 new tests (109 total)

**Key Code — Decode-compat fields:**
```swift
public struct LottieLayer: Codable, Equatable {
    // ... existing fields ...

    // PR#12: Decode-compat fields (ignored by compiler)
    public let ddd: Int?       // 3D layer flag
    public let sr: Float?      // Time stretch
    public let ao: Int?        // Auto-orient
    public let hasMask: Bool?  // Has mask
    public let td: Int?        // Track matte definition
    public let ef: [LottieEffect]?  // Effects array
}
```

**Key Code — SmokeRunner:**
```swift
public struct SmokeRunner {
    public enum Stage: String {
        case decode, lottie_validate, compile, sceneir_validate, success
    }

    public struct TestResult {
        public let file: String
        public let expected: String  // "PASS" or error category
        public let stage: Stage
        public let errorCategory: String?
        public let errorMessage: String?
        public var passed: Bool { expected == "PASS" ? stage == .success : stage != .success }
    }

    public static func runAll(manifestData: Data, loadFile: (String) -> Data?) -> [TestResult] {
        // 1. Decode manifest
        // 2. For each entry: runSingle()
    }

    public static func runSingle(file: String, expect: String, loadFile: ...) -> TestResult {
        // 1. Load file
        // 2. JSONDecoder.decode(LottieAnimation.self)
        // 3. LottieValidator.validate()
        // 4. LottieToSceneIRCompiler.compile()
        // 5. SceneIRValidator.validate()
        // Return stage where it stopped + error info
    }
}
```

---

### PR#13: DeviceSmokeApp (2026-01-17)

**Task:** iOS Xcode target for on-device testing

**Deliverables:**
- DeviceSmokeApp Xcode target in animi.xcodeproj
- ContentView with test list
- Uses SmokeRunner from LottieImport module
- RealInputs/ copied to app bundle
- No new unit tests

**Key Code — ContentView:**
```swift
struct ContentView: View {
    @State private var results: [SmokeRunner.TestResult] = []
    @State private var isRunning = false

    var body: some View {
        NavigationView {
            List {
                Section("Results (\(results.filter { $0.passed }.count)/\(results.count) passed)") {
                    ForEach(results, id: \.file) { result in
                        ResultRow(result: result)
                    }
                }
            }
            .navigationTitle("Device Smoke Tests")
            .toolbar {
                Button("Run Tests") { runTests() }
            }
        }
    }

    private func runTests() {
        isRunning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let manifestURL = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "RealInputs")!
            let results = SmokeRunner.runAll(manifestData: try! Data(contentsOf: manifestURL)) { filename in
                // Load from Bundle.main
            }
            DispatchQueue.main.async {
                self.results = results
                isRunning = false
            }
        }
    }
}
```

---

### PR#15: Layer Out Clamp (2026-01-17)

**Task:** Clamp layer.op to frameCount (real_4.json fix)

**Problem:** Lottie allows layer.op > animation.op, SceneIR requires out <= frameCount

**Deliverables:**
- Clamp out in LottieToSceneIRCompiler.compileLayer()
- Non-positive duration check after clamp
- 2 new tests (111 total)
- real_4.json → PASS

**Key Code:**
```swift
// In compileLayer():
let frameCount = Int(animation.op - animation.ip)
let inFrame = Int(layer.ip - animation.ip)
let rawOut = Int(layer.op - animation.ip)

// PR#15: Clamp to frameCount
let outFrame = min(max(rawOut, 0), frameCount)

// Check for non-positive duration after clamp
if outFrame <= inFrame {
    return .failure(.animationInvalid(
        message: "lottie: layer '\(nodeId)' has non-positive duration after out clamp (in=\(inFrame), out=\(outFrame), frameCount=\(frameCount))"
    ))
}
```

---

### PR#16: SceneIR Inspector + Static Preview (2026-01-17)

**Task:** Transform DeviceSmokeApp into SceneIR Inspector

**Deliverables:**
- DetailedResult API with pipeline artifacts
- Node tree helpers (nodeIndex, childrenByParent, rootNodes)
- DetailView with 3 tabs: Inspector / Preview / JSON
- Mat3 for 2D affine transforms
- PreviewCanvas with renderOrder + worldTransform caching
- 3 new tests (114 total)

**Key Code — DetailedResult:**
```swift
public struct DetailedResult {
    public let testResult: TestResult
    public let lottie: LottieAnimation?
    public let sceneIR: SceneIR?
    public let sceneIRJson: String?
    public let nodeIndex: [String: SceneIRNode]
    public let childrenByParent: [String?: [SceneIRNode]]
    public let rootNodes: [SceneIRNode]
}
```

**Key Code — Mat3:**
```swift
struct Mat3 {
    var a, b, tx: CGFloat  // [a, b, tx]
    var c, d, ty: CGFloat  // [c, d, ty]
                           // [0, 0, 1] implicit

    static let identity = Mat3(a: 1, b: 0, tx: 0, c: 0, d: 1, ty: 0)

    static func translate(x: CGFloat, y: CGFloat) -> Mat3 {
        Mat3(a: 1, b: 0, tx: x, c: 0, d: 1, ty: y)
    }

    static func scale(x: CGFloat, y: CGFloat) -> Mat3 {
        Mat3(a: x, b: 0, tx: 0, c: 0, d: y, ty: 0)
    }

    static func rotate(_ radians: CGFloat) -> Mat3 {
        let cos = cos(radians), sin = sin(radians)
        return Mat3(a: cos, b: -sin, tx: 0, c: sin, d: cos, ty: 0)
    }

    func multiply(_ other: Mat3) -> Mat3 {
        Mat3(
            a: a * other.a + b * other.c,
            b: a * other.b + b * other.d,
            tx: a * other.tx + b * other.ty + tx,
            c: c * other.a + d * other.c,
            d: c * other.b + d * other.d,
            ty: c * other.tx + d * other.ty + ty
        )
    }
}
```

**Key Code — World Transform with caching:**
```swift
private func computeWorldTransform(for node: SceneIRNode, cache: inout [String: Mat3]) -> Mat3 {
    if let cached = cache[node.id] { return cached }

    // Get parent's world transform (recursively)
    let parentWorld: Mat3
    if let parentId = node.parent, let parentNode = nodeIndex[parentId] {
        parentWorld = computeWorldTransform(for: parentNode, cache: &cache)
    } else {
        parentWorld = .identity
    }

    // local = T(p) * R(r) * S(s) * T(-a)
    let p = node.tr?.p?.v ?? [0, 0]
    let r = node.tr?.r?.v ?? 0
    let s = node.tr?.s?.v ?? [1, 1]
    let a = node.tr?.a?.v ?? [0, 0]

    let world = parentWorld
        * Mat3.translate(x: CGFloat(p[0]), y: CGFloat(p[1]))
        * Mat3.rotate(CGFloat(r))
        * Mat3.scale(x: CGFloat(s[0]), y: CGFloat(s[1]))
        * Mat3.translate(x: -CGFloat(a[0]), y: -CGFloat(a[1]))

    cache[node.id] = world
    return world
}
```

---

### PR#17: Real Images (2026-01-18)

**Task:** Load real images from bundle:// URI

**Deliverables:**
- ImageResolver with bundle:// parsing and caching
- PreviewCanvas draws CGImage with transform (not boundingRect)
- Precomp size from resources.precomps[ref].sceneIR.canvas
- @State cache + .task(id:) for efficient image loading
- Test files: minimal_pass_with_image.json, minimal_pass_with_image_rotated.json

**Key Code — ImageResolver:**
```swift
final class ImageResolver {
    private let baseSubdirectory: String?
    private var cache: [String: CGImage] = [:]

    func resolveImage(uri: String) -> CGImage? {
        if let cached = cache[uri] { return cached }

        guard uri.hasPrefix("bundle://") else { return nil }
        let path = String(uri.dropFirst("bundle://".count))

        // Split: "images/foo.png" → subdir="images", name="foo", ext="png"
        let (subdir, filename) = splitPath(path)
        let (name, ext) = splitFilename(filename)

        // Full subdir: "RealInputs" + "images" = "RealInputs/images"
        let fullSubdir = [baseSubdirectory, subdir].compactMap { $0 }.joined(separator: "/")

        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: fullSubdir),
              let image = UIImage(contentsOfFile: url.path)?.cgImage else {
            return nil
        }

        cache[uri] = image
        return image
    }
}
```

**Key Code — Transform-based image drawing (Blocker fix):**
```swift
// WRONG: Loses rotation/scale
// context.draw(image, in: boundingRect)

// CORRECT: Apply world transform to context
private func drawImage(context: GraphicsContext, cgImage: CGImage, transform: Mat3, localRect: CGRect) {
    var ctx = context
    ctx.concatenate(transform.cgAffineTransform)
    ctx.draw(Image(decorative: cgImage, scale: 1.0), in: localRect)
}
```

---

## Quick Reference

### Common Commands

```bash
# Build package
cd TVEEngine && swift build

# Run tests
cd TVEEngine && swift test

# Compile Lottie
.build/debug/tve-tool compile-lottie input.json output.json

# Validate Lottie
.build/debug/tve-tool validate-lottie animation.json
```

### Common Errors & Fixes

| Error | Cause | Fix |
|-------|-------|-----|
| `fps must be integer` | Lottie fr is 29.97 | Round fps to integer |
| `layer.ind is required` | Missing ind | Add ind to all layers |
| `markers are forbidden` | markers array | Remove markers |
| `blend mode X is forbidden` | bm != 0 | Set bm=0 or remove |
| `node has out (X) out of range` | layer.op > anim.op | Fixed by PR#15 |
| `vec2 value has no components` | Empty position array | Ensure arrays have values |
| `animated shape path not supported` | Keyframed path | Use static path |

### Lottie → SceneIR Mapping

| Lottie | SceneIR |
|--------|---------|
| `layer.ind: N` | `node.id: "l_N"` |
| `layer.parent: M` | `node.parent: "l_M"` |
| `layer.ip - anim.ip` | `node.in` |
| `layer.op - anim.ip` | `node.out` (clamped) |
| `layer.st - anim.ip` | `node.start` (nil if absent) |
| `ks.r` (degrees) | `tr.r` (radians) |
| `ks.s` (percent, [100,100]) | `tr.s` (normalized, [1,1]) |
| `ks.o` (0-100) | `tr.o` (0.0-1.0) |
| `asset.u + asset.p` | `bundle://\(u)\(p)` |
| `layer.tt: 1` | `matte.mode: "alpha"` |
| `layer.tt: 2` | `matte.mode: "inverted"` |

---

## Future Work

Based on PR documentation:

- **PR#25**: Pass MediaBlock.cornerRadius to ext for clipping
- Shape path rendering (currently placeholder rectangle)
- Masks/matte visualization in Preview
- Stroke support for shapes
- Gradient support
- Precomp playback (animation inside slots)

---

## PR-by-PR Implementation Details (PR#18-24)

### PR#18: SceneIR Spec v1 Compliance (2026-01-19)

**Task:** 4 specification compliance fixes

**Deliverables:**
- `time` field for precomp nodes (required root-level field, constant 0.0 in v1)
- Animated mask path support with morph topology validation
- Forbid `in >= out` (zero-duration nodes invalid)
- Canonicalizer preserves empty renderOrder (no auto-generation)

**PR#18-fixup:**
- Frame offset: `frame = max(0, Int((kf.t ?? 0) - ip))`
- Silent skip of missing shape → ANIMATION_INVALID error
- Added i/o tangent topology validation

**Key Code — Precomp time validation:**
```swift
// PR#18: Precomp node MUST have time field, and it must be constant 0.0
guard let time = node.time else {
    return .templateInvalid(
        message: "sceneir: precomp node '\(node.id)' missing required 'time' field"
    )
}
guard time.t == "float", time.v == 0.0, time.k == nil || time.k!.isEmpty else {
    return .templateInvalid(
        message: "sceneir: precomp node '\(node.id)' time must be constant 0.0"
    )
}
```

---

### PR#19: Animated Mask Path Frame Clamp + Dedup (2026-01-19)

**Task:** Strengthen animated mask path support with edge-case handling

**Deliverables:**
- Upper frame clamp: `frame = min(max(raw, 0), frameCount)`
- Dedup policy: when multiple keyframes map to same frame after clamp, last wins
- 4 new fixtures for clamp/dedup scenarios
- 4 new tests

**Key Code — Frame clamp and dedup:**
```swift
// PR#19: Convert frame with clamp to [0, frameCount]
let raw = Int((kf.t ?? 0) - ip)
let frame = min(max(raw, 0), frameCount)

// PR#19: Dedup - if multiple keyframes map to same frame, last wins
var dedupDict: [Int: KeyframePath] = [:]
for kf in sceneKeyframes {
    dedupDict[kf.f] = kf  // overwrite = last wins
}
let sortedUnique = dedupDict.values.sorted { $0.f < $1.f }
```

---

### PR#20: Template SmokeRunner + Folder-Based Bundle (2026-01-19)

**Task:** Full template bundle pipeline with Lottie animation loading

**Deliverables:**
- TemplateSmokeRunner: decode → validate → load animations → compile → validate
- Animation resolver loads Lottie from `animations/` folder
- Precomp embedding in `resources.precomps`
- `pc_*` nodes reference embedded precomps via precompKey contract
- durationFrames contract: `frameCount = durationFrames`, in=0 out=durationFrames

**Pipeline Stages:**
```
template.json → decode → template_validate → load_animation → lottie_validate →
→ lottie_compile → compile → sceneir_validate → success
```

**Key Code — Precomp key contract:**
```swift
/// Contract: precompKey(animationId) = "anim_\(animationId)"
public static func precompKey(for animationId: String) -> String {
    return "anim_\(animationId)"
}
```

---

### PR#21: Template Bundles + images/ Resolver (2026-01-19)

**Task:** Template bundles in app with image loading and validation

**Deliverables:**
- `SceneResources.images: [String: String]?` field
- `load_image` stage in pipeline (before load_animation)
- RESOURCE_MISSING for missing image file
- RESOURCE_INVALID for invalid image (ImageIO validation on Apple platforms)
- DeviceSmokeApp: Templates section + TemplateDetailView
- RealTemplates/ folder with manifest.json

**Template Bundle Structure:**
```
<MyTemplate>/
  template.json          ← Main template file
  images/
    ...                  ← Image assets
  animations/
    <animationId>.json   ← Lottie animation files
```

**Key Code — ImageIO validation:**
```swift
#if canImport(ImageIO)
guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil) else {
    return .failure(.resourceInvalid(message: "Image could not be decoded"))
}
guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int else {
    return .failure(.resourceInvalid(message: "Image has no pixel dimensions"))
}
#endif
```

---

### PR#22: Runtime User Photo Binding (2026-01-19)

**Task:** Runtime binding of user photos into MediaBlocks

**Deliverables:**
- `SceneIRUserContentBinder.applyImage()` — modifies only `img_<blockId>`, NOT `mb_<blockId>`
- `UserContentStorage` — copy + normalize orientation to sandbox
- `sandbox://user/` URI support in ImageResolver
- Cover+center transform calculation
- Error handling (no silent fallback)
- 9 unit tests + PhotosPicker UI

**PR#22-fixup:** Critical bug fix — renderOrder contained non-renderable nodes:
- Added `NodeType.isRenderable` (image/shape/precomp = true, group/null = false)
- `buildRenderOrder()` now emits only renderable nodes
- Validator checks renderOrder invariants

**Key Code — Cover+center transform:**
```swift
// cover: scale to fill slot completely
let scaleFit = max(slotW / contentW, slotH / contentH)

// anchor at center of user image
let anchorX = contentW / 2
let anchorY = contentH / 2

let newTransform = NodeTransform(
    p: TrackVec2.constant([0, 0]),           // position in parent space
    r: TrackFloat.constant(0),               // no rotation
    s: TrackVec2.constant([scaleFit, scaleFit]),  // cover scale
    a: TrackVec2.constant([anchorX, anchorY])     // center anchor
)
```

**Key Code — NodeType.isRenderable:**
```swift
public var isRenderable: Bool {
    switch self {
    case .image, .shape, .precomp: return true
    case .group, .null: return false
    }
}
```

---

### PR#23: PreviewCanvas Transform Unit Model Fix (2026-01-19)

**Task:** Fix transform calculation — photo appeared in wrong position

**Root Cause:** canvasScale was applied per-node → `canvasScale^N` accumulation in deep hierarchies

**Solution:** canvasScale applied ONCE at root level as base parentWorld:
```swift
} else {
    // PR#23-fixup: Apply canvasScale once at root level
    parentWorld = Mat3.scale(x: canvasScale, y: canvasScale)
}
```

**Unit Model Contract:**
| Parameter | Units | canvasScale |
|-----------|-------|-------------|
| `p` (position) | canvas coordinates | ❌ NOT multiplied |
| `s` (scale) | local scale (coverScale) | ❌ NOT multiplied |
| `a` (anchor) | resource pixels | ❌ NOT multiplied |
| **root parentWorld** | — | ✅ `scale(canvasScale)` |

**Deliverables:**
- canvasScale in root parentWorld instead of `.identity`
- Removed canvasScale from per-node px/sx
- Swift Testing tests (Mat3TransformTests)

---

### PR#24: MediaBlock Content Clipping (2026-01-19)

**Task:** Clip MediaBlock content (img_*/pc_*) by slotRect

**Approach:**
- Single pass through renderOrder (z-order preserved)
- Clip on-the-fly for each node with parent=mb_*
- Container-local space (avoid double transform)

**Algorithm:**
```
for nodeId in renderOrder:
    if node is img_*/pc_* with parent mb_*:
        1. Apply container world transform
        2. Clip by slotRect centered at (0,0)
        3. Apply node local transform
        4. Draw content
    else:
        Draw normally with world transform
```

**PR#24-fixup:** Placeholder draws slotPath (clipRect), not localRect:
```swift
} else {
    // PR#24-fixup: Placeholder draws slotPath, NOT localRect
    ctx.fill(slotPath, with: .color(color.opacity(0.25)))
    ctx.stroke(slotPath, with: .color(color), lineWidth: 1)
}
```

**Key Code — MediaBlockClipInfo:**
```swift
private struct MediaBlockClipInfo {
    let containerWorld: Mat3       // mb_* world transform
    let nodeLocal: Mat3            // img_*/pc_* local transform (relative to container)
    let slotW: CGFloat             // slot width in canvas coordinates
    let slotH: CGFloat             // slot height in canvas coordinates
    let cornerRadius: CGFloat      // corner radius (0 if not specified)
}
```

---

*Document generated from PR#1-24 review documents*
*Total: ~12,396 lines of code, 150 tests, 83 fixtures*
*Development: 2026-01-14 — 2026-01-20 (7 days)*
