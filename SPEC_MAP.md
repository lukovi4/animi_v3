# SPEC_MAP: Module → Specification Mapping

**Purpose:** Map implemented modules to specification sections for tech lead review.

---

## Module Overview

| Module | Primary File(s) | Implements |
|--------|-----------------|------------|
| CoreTypes | ImportError.swift | Error taxonomy |
| TemplateSpec | Template.swift, TemplateValidator.swift | Template JSON format |
| SceneIR | SceneIR.swift, SceneIRValidator.swift, SceneIRCanonicalizer.swift | SceneIR format |
| LottieImport | Lottie.swift, LottieValidator.swift, LottieToSceneIRCompiler.swift | Lottie import |
| Importer | TemplateToSceneIRCompiler.swift | Template compilation |
| TVEToolCore | CLIParser.swift | CLI interface |
| tve-tool | main.swift | CLI executable |

---

## Detailed Mapping

### 1. CoreTypes

**File:** `Sources/CoreTypes/ImportError.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| `ImportError.templateInvalid` | Error Categories → TEMPLATE_INVALID |
| `ImportError.templateProfileUnsupported` | Error Categories → TEMPLATE_PROFILE_UNSUPPORTED |
| `ImportError.animationInvalid` | Error Categories → ANIMATION_INVALID |
| `ImportError.lottieUnsupported` | Error Categories → LOTTIE_UNSUPPORTED |
| `ImportError.resourceInvalid` | Error Categories → RESOURCE_INVALID |
| `ImportError.bindingInvalid` | Error Categories → BINDING_INVALID |
| `ImportError.compileFailed` | Error Categories → COMPILE_FAILED |

---

### 2. TemplateSpec

**Files:**
- `Sources/TemplateSpec/Template.swift`
- `Sources/TemplateSpec/TemplateValidator.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| `Template` struct | Template JSON Schema → Root |
| `Scene` struct | Template JSON Schema → Scene |
| `MediaBlock` struct | Template JSON Schema → MediaBlock |
| `AnimationBlock` struct | Template JSON Schema → AnimationBlock |
| `SlotRect` struct | Template JSON Schema → SlotRect |
| `FitMode` enum (.contain, .cover) | Template JSON Schema → FitMode |
| `Alignment` struct | Template JSON Schema → Alignment |
| `TemplateValidator.validate()` | Template Validation Rules |

**Validation Rules Implemented:**
- schemaVersion must be 1
- Unique slot IDs
- Valid slotRect dimensions (w > 0, h > 0)
- Valid animationConfigurations references

---

### 3. SceneIR

**Files:**
- `Sources/SceneIR/SceneIR.swift`
- `Sources/SceneIR/SceneIRValidator.swift`
- `Sources/SceneIR/SceneIRCanonicalizer.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| `SceneIR` struct | SceneIR Schema → Root |
| `SceneIRCanvas` struct | SceneIR Schema → Canvas |
| `SceneIRNode` struct | SceneIR Schema → Node |
| `NodeType` enum | SceneIR Schema → NodeType |
| `NodeTransform` struct | SceneIR Schema → Transform |
| `NodePayload` enum | SceneIR Schema → Payload |
| `ImagePayload` struct | SceneIR Schema → ImagePayload |
| `PrecompPayload` struct | SceneIR Schema → PrecompPayload |
| `ShapePayload` struct | SceneIR Schema → ShapePayload |
| `TrackFloat` struct | SceneIR Schema → Tracks → Float |
| `TrackVec2` struct | SceneIR Schema → Tracks → Vec2 |
| `TrackColor` struct | SceneIR Schema → Tracks → Color |
| `TrackPath` struct | SceneIR Schema → Tracks → Path |
| `KeyframeFloat` struct | SceneIR Schema → Keyframes |
| `KeyframeVec2` struct | SceneIR Schema → Keyframes |
| `Easing` struct | SceneIR Schema → Easing |
| `Mask` struct | SceneIR Schema → Masks |
| `TrackMatte` struct | SceneIR Schema → TrackMatte |
| `SceneIRResources` struct | SceneIR Schema → Resources |
| `ImageResource` struct | SceneIR Schema → Resources → Images |
| `PrecompResource` struct | SceneIR Schema → Resources → Precomps |
| `SceneIRValidator.validate()` | SceneIR Validation Rules |
| `SceneIRCanonicalizer.canonicalize()` | SceneIR Canonicalization Rules |

**Validation Rules Implemented:**
- version must be 1
- requires must contain "core.v1"
- in/out within [0, frameCount]
- All renderOrder IDs must exist in nodes
- Parent references must be valid
- image nodes must have res
- precomp nodes must have ref
- shape nodes must have path + fill

**Canonicalization Rules:**
- Sort nodes by id
- Sort keyframes by frame number

---

### 4. LottieImport

**Files:**
- `Sources/LottieImport/Lottie.swift`
- `Sources/LottieImport/LottieValidator.swift`
- `Sources/LottieImport/LottieToSceneIRCompiler.swift`
- `Sources/LottieImport/Smoke/SmokeRunner.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| `LottieAnimation` struct | Lottie Import Spec → Animation |
| `LottieLayer` struct | Lottie Import Spec → Layer |
| `LottieLayerType` enum | Lottie Import Spec → LayerType |
| `LottieTransform` struct | Lottie Import Spec → Transform |
| `LottieAnimatedProperty` struct | Lottie Import Spec → AnimatedProperty |
| `LottieValue` enum | Lottie Import Spec → Value |
| `LottieKeyframe` struct | Lottie Import Spec → Keyframe |
| `LottieMask` struct | Lottie Import Spec → Mask |
| `LottieAsset` struct | Lottie Import Spec → Asset |
| `LottieShapeItem` struct | Lottie Import Spec → ShapeItem |
| `LottieValidator.validate()` | Lottie Validation Rules |
| `LottieToSceneIRCompiler.compile()` | Lottie → SceneIR Mapping |
| `SmokeRunner` | Testing Framework |

**Validation Rules Implemented:**
- fps must be integer
- layer.ind required
- layer.ind must be unique
- No markers
- Blend mode must be 0 (or absent)
- No skew (ks.sk)
- No expressions (x field)
- Supported layer types only (0, 2, 3, 4)
- Animated shape paths → LOTTIE_UNSUPPORTED
- Animated mask paths → LOTTIE_UNSUPPORTED
- Image assets must have w/h → RESOURCE_INVALID

**Lottie → SceneIR Mapping:**

| Lottie | SceneIR | Notes |
|--------|---------|-------|
| `layer.ind` | `node.id = "l_\(ind)"` | |
| `layer.parent` | `node.parent = "l_\(parent)"` | |
| `layer.ip - anim.ip` | `node.in` | |
| `layer.op - anim.ip` | `node.out` | Clamped to frameCount (PR#15) |
| `layer.st - anim.ip` | `node.start` | nil if st absent |
| `ks.p` | `tr.p` | Position |
| `ks.r` (degrees) | `tr.r` (radians) | × π/180 |
| `ks.s` (percent) | `tr.s` (normalized) | ÷ 100 |
| `ks.o` (0-100) | `tr.o` (0-1) | ÷ 100 |
| `ks.a` | `tr.a` | Anchor |
| `layer.tt` | `node.matte` | 1=alpha, 2=inverted |
| `asset.u + asset.p` | `resource.uri` | `bundle://\(u)\(p)` |
| `layers` (reversed) | `renderOrder` | Lottie[0]=top → reverse |

**Vec2 Normalization (PR#11):**
- `[x, y, z]` → `[x, y]` (drop Z)
- `[x]` → `[x, x]` (duplicate)
- `[]` → ANIMATION_INVALID

---

### 5. Importer

**File:** `Sources/Importer/TemplateToSceneIRCompiler.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| `TemplateToSceneIRCompiler.compile()` | Template → SceneIR Mapping |
| Root group node | Node Generation |
| mb_* null nodes | MediaBlock → Node |
| img_* image nodes | MediaBlock → Image Node |
| Fit scale calculation | Image Scaling (contain/cover) |
| Anchor calculation | Image Alignment |

**Template → SceneIR Mapping:**

| Template | SceneIR |
|----------|---------|
| `MediaBlock.id` | `mb_\(id)` (null), `img_\(id)` (image) |
| `slotRect.x, y` | `mb_*.tr.p` |
| `content.fit` | `img_*.tr.s` (calculated) |
| `content.alignment` | `img_*.tr.a` (calculated) |

---

### 6. TVEToolCore

**File:** `Sources/TVEToolCore/CLIParser.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| `TVEToolCommand` enum | CLI Commands |
| `CLIParser.parse()` | CLI Argument Parsing |
| `validate` command | CLI → validate |
| `compile` command | CLI → compile |
| `validate-lottie` command | CLI → validate-lottie |
| `compile-lottie` command | CLI → compile-lottie |
| `help` command | CLI → help |

---

### 7. tve-tool

**File:** `Sources/tve-tool/main.swift`

| Implementation | Spec Section (Expected) |
|----------------|-------------------------|
| CLI entry point | CLI Executable |
| Exit code 0 (success) | CLI Exit Codes |
| Exit code 1 (error) | CLI Exit Codes |
| Error output to stderr | CLI Error Handling |

---

## Implementation Status

| Module | Status | Notes |
|--------|--------|-------|
| CoreTypes | ✅ Complete | All error categories |
| TemplateSpec | ✅ Complete | Model + validation |
| SceneIR | ✅ Complete | Model + validation + canonicalization |
| LottieImport | ✅ Complete | Model + validation + compilation |
| Importer | ✅ Complete | Template compilation |
| TVEToolCore | ✅ Complete | CLI parsing |
| tve-tool | ✅ Complete | CLI executable |

---

## Areas Requiring Spec Verification

| Area | Question | PR |
|------|----------|-----|
| normalizeVec2 `[x]` → `[x, x]` | Is this correct per spec? | PR#11 |
| TEMPLATE_INVALID for SceneIR errors | Category naming correct? | PR#2 |
| Canonicalizer sorts nodes by id | Does this match spec requirements? | PR#2 |
| Transform order T×R×S×T(-a) | Matches Lottie math model? | PR#10, PR#16 |
| Layer out clamp to frameCount | Spec allows layer.op > anim.op? | PR#15 |
| TrackMatte adjacency in renderOrder | Spec requires matte before base? | PR#10 |

---

*Document prepared for tech lead review of PR#1–PR#17*
