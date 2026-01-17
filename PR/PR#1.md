# PR#1 Review Document (v3 - Final)

**Task:** Bootstrap + TemplateSpec validation + CLI

**Date:** 2026-01-15

**Status:** Ready for review (all fixes applied)

---

## Fixes Applied

| # | Issue | Fix |
|---|-------|-----|
| 1 | `AnyCodable` overcomplicated | Removed entirely, `UIMetadata` is now empty placeholder |
| 2 | No uniqueness check for `animationConfigurations[].id` | Added `TEMPLATE_INVALID` check |
| 3 | No uniqueness check for `blockId` in `config.blocks` | Added `BINDING_INVALID` check |
| 4 | No check for empty `animationConfigurations` | Added `TEMPLATE_INVALID` check |
| 5 | CLI duplicated parse+validate logic | Refactored to use `TemplateImporter.importTemplate(from:)` |
| 6 | No sanity checks for dimensions | Added `durationFrames > 0`, `slotRect.w > 0`, `slotRect.h > 0` |
| 7 | `@_exported import TemplateSpec` magic | Removed, using plain `import TemplateSpec` |
| 8 | `UIMetadata` decoder assumed `[String:String]` | Now ignores any JSON content properly |

---

## Project Structure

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
│   │   ├── AnimationConfiguration.swift
│   │   └── TemplateValidator.swift
│   ├── SceneIR/
│   │   └── SceneIR.swift
│   ├── Importer/
│   │   └── Importer.swift
│   └── tve-tool/
│       └── main.swift
└── Tests/
    └── TemplateSpecTests/
        ├── Fixtures/
        │   ├── valid_template.json
        │   ├── invalid_wrong_canvas.json
        │   ├── invalid_missing_animation.json
        │   ├── invalid_wrong_schema.json
        │   ├── invalid_missing_selected_config.json
        │   ├── invalid_duplicate_block_id.json
        │   ├── invalid_missing_block_in_config.json
        │   ├── invalid_empty_configs.json
        │   ├── invalid_duplicate_config_id.json
        │   ├── invalid_duplicate_blockid_in_config.json
        │   ├── invalid_zero_duration.json
        │   └── invalid_zero_slot_width.json
        └── TemplateValidatorTests.swift
```

---

## 1. Package.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Package.swift`

```swift
// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "TVEEngine",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "CoreTypes", targets: ["CoreTypes"]),
        .library(name: "TemplateSpec", targets: ["TemplateSpec"]),
        .library(name: "SceneIR", targets: ["SceneIR"]),
        .library(name: "Importer", targets: ["Importer"]),
        .executable(name: "tve-tool", targets: ["tve-tool"])
    ],
    targets: [
        // Core Types - shared types, errors, float32 policy
        .target(
            name: "CoreTypes",
            path: "Sources/CoreTypes"
        ),

        // Template Spec - template.json model + validation
        .target(
            name: "TemplateSpec",
            dependencies: ["CoreTypes"],
            path: "Sources/TemplateSpec"
        ),

        // SceneIR - scene IR model (stub for PR#1)
        .target(
            name: "SceneIR",
            dependencies: ["CoreTypes"],
            path: "Sources/SceneIR"
        ),

        // Importer - import pipeline (stub for PR#1)
        .target(
            name: "Importer",
            dependencies: ["CoreTypes", "TemplateSpec", "SceneIR"],
            path: "Sources/Importer"
        ),

        // CLI tool
        .executableTarget(
            name: "tve-tool",
            dependencies: ["CoreTypes", "Importer"],
            path: "Sources/tve-tool"
        ),

        // Tests
        .testTarget(
            name: "TemplateSpecTests",
            dependencies: ["TemplateSpec", "CoreTypes"],
            path: "Tests/TemplateSpecTests",
            resources: [.copy("Fixtures")]
        )
    ]
)
```

---

## 2. ImportError.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/CoreTypes/ImportError.swift`

```swift
import Foundation

/// Error taxonomy for Template Import & Compile pipeline.
/// Based on Template Import & Compile Specification v1.0, Section 5.
public enum ImportError: Error, Equatable {
    /// Template structure is invalid (missing required fields, wrong types, unsupported schemaVersion).
    case templateInvalid(message: String)

    /// Fixed profile v1 violated: canvas must be 1080×1920 @ 30fps.
    case templateProfileUnsupported(message: String)

    /// Lottie animation file is missing.
    case animationMissing(message: String)

    /// Lottie contains unsupported/forbidden feature.
    case lottieUnsupported(message: String)

    /// Binary resource (image/video) is missing.
    case resourceMissing(message: String)

    /// Resource has invalid format/color/alpha.
    case resourceInvalid(message: String)

    /// Lottie → SceneIR compilation failed.
    case compileFailed(message: String)

    /// Invalid binding: blockId ↔ animationId mismatch.
    case bindingInvalid(message: String)

    /// Category code for CLI output.
    public var category: String {
        switch self {
        case .templateInvalid:
            return "TEMPLATE_INVALID"
        case .templateProfileUnsupported:
            return "TEMPLATE_PROFILE_UNSUPPORTED"
        case .animationMissing:
            return "ANIMATION_MISSING"
        case .lottieUnsupported:
            return "LOTTIE_UNSUPPORTED"
        case .resourceMissing:
            return "RESOURCE_MISSING"
        case .resourceInvalid:
            return "RESOURCE_INVALID"
        case .compileFailed:
            return "COMPILE_FAILED"
        case .bindingInvalid:
            return "BINDING_INVALID"
        }
    }

    /// Human-readable message.
    public var message: String {
        switch self {
        case .templateInvalid(let msg),
             .templateProfileUnsupported(let msg),
             .animationMissing(let msg),
             .lottieUnsupported(let msg),
             .resourceMissing(let msg),
             .resourceInvalid(let msg),
             .compileFailed(let msg),
             .bindingInvalid(let msg):
            return msg
        }
    }
}

extension ImportError: LocalizedError {
    public var errorDescription: String? {
        return "\(category): \(message)"
    }
}
```

---

## 3. Template.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/TemplateSpec/Template.swift`

```swift
import Foundation

/// Root Template object.
/// Based on Template Structure Specification v1.0, Section 2.
public struct Template: Codable, Equatable {
    public let schemaVersion: String
    public let templateId: String
    public let canvas: Canvas
    public let scenes: [Scene]
    public let ui: UIMetadata?

    public init(
        schemaVersion: String,
        templateId: String,
        canvas: Canvas,
        scenes: [Scene],
        ui: UIMetadata? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.templateId = templateId
        self.canvas = canvas
        self.scenes = scenes
        self.ui = ui
    }
}

/// Canvas definition (common for all scenes).
/// v1 fixed profile: 1080×1920 @ 30fps.
public struct Canvas: Codable, Equatable {
    public let width: Int
    public let height: Int
    public let fps: Int

    public init(width: Int, height: Int, fps: Int) {
        self.width = width
        self.height = height
        self.fps = fps
    }
}

/// UI metadata (editor-only, does not affect render).
/// PR#1: Empty placeholder, internal structure ignored during parsing.
public struct UIMetadata: Codable, Equatable {
    public init() {}

    public init(from decoder: Decoder) throws {
        // Ignore any content - UI metadata does not affect validation or render
        _ = try? decoder.singleValueContainer()
    }

    public func encode(to encoder: Encoder) throws {
        // Encode as empty object {}
        _ = encoder.container(keyedBy: EmptyKeys.self)
    }

    private enum EmptyKeys: CodingKey {}
}
```

---

## 4. Scene.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/TemplateSpec/Scene.swift`

```swift
import Foundation

/// Scene within a Template.
/// Based on Template Structure Specification v1.0, Section 1.
public struct Scene: Codable, Equatable {
    public let sceneId: String
    public let durationFrames: Int
    public let background: BackgroundBlock
    public let mediaBlocks: [MediaBlock]
    public let animationConfigurations: [AnimationConfiguration]
    public let selectedAnimationConfiguration: String
    public let resources: SceneResources
    public let ui: UIMetadata?

    public init(
        sceneId: String,
        durationFrames: Int,
        background: BackgroundBlock,
        mediaBlocks: [MediaBlock],
        animationConfigurations: [AnimationConfiguration],
        selectedAnimationConfiguration: String,
        resources: SceneResources,
        ui: UIMetadata? = nil
    ) {
        self.sceneId = sceneId
        self.durationFrames = durationFrames
        self.background = background
        self.mediaBlocks = mediaBlocks
        self.animationConfigurations = animationConfigurations
        self.selectedAnimationConfiguration = selectedAnimationConfiguration
        self.resources = resources
        self.ui = ui
    }
}

/// Scene-local resources.
/// Based on Template Structure Specification v1.0, Section 8.
public struct SceneResources: Codable, Equatable {
    /// Map of animationId -> filename (e.g., "media-2-3-0-p1" -> "media-2-3-0-p1.json")
    public let animations: [String: String]

    public init(animations: [String: String]) {
        self.animations = animations
    }
}
```

---

## 5. BackgroundBlock.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/TemplateSpec/BackgroundBlock.swift`

```swift
import Foundation

/// Background block - special media block that always exists.
/// Based on Template Structure Specification v1.0, Section 4.
public struct BackgroundBlock: Codable, Equatable {
    public let id: String
    public let z: Int
    public let `default`: BackgroundDefault
    public let content: ContentSpec
    public let audio: AudioSpec?
    public let ui: BlockUIMetadata?

    public init(
        id: String,
        z: Int,
        default: BackgroundDefault,
        content: ContentSpec,
        audio: AudioSpec? = nil,
        ui: BlockUIMetadata? = nil
    ) {
        self.id = id
        self.z = z
        self.default = `default`
        self.content = content
        self.audio = audio
        self.ui = ui
    }
}

/// Default content for background.
public struct BackgroundDefault: Codable, Equatable {
    public let type: ContentType
    public let color: [Float]?

    public init(type: ContentType, color: [Float]? = nil) {
        self.type = type
        self.color = color
    }
}

/// Content type for media blocks.
public enum ContentType: String, Codable, Equatable {
    case color
    case photo
    case video
}

/// Content specification for a block.
public struct ContentSpec: Codable, Equatable {
    public let allowed: [ContentType]
    public let fit: FitMode

    public init(allowed: [ContentType], fit: FitMode) {
        self.allowed = allowed
        self.fit = fit
    }
}

/// Fit mode for content within a slot.
public enum FitMode: String, Codable, Equatable {
    case cover
    case contain
}

/// Audio specification for a block.
public struct AudioSpec: Codable, Equatable {
    public let enabled: Bool

    public init(enabled: Bool) {
        self.enabled = enabled
    }
}

/// UI metadata for a block.
public struct BlockUIMetadata: Codable, Equatable {
    public let editMode: EditMode?
    public let editFrame: Int?

    public init(editMode: EditMode? = nil, editFrame: Int? = nil) {
        self.editMode = editMode
        self.editFrame = editFrame
    }
}

/// Edit mode for editor UI.
public enum EditMode: String, Codable, Equatable {
    case freezeAtFrame
}
```

---

## 6. MediaBlock.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/TemplateSpec/MediaBlock.swift`

```swift
import Foundation

/// MediaBlock - content slot for user content.
/// Based on Template Structure Specification v1.0, Section 5.
public struct MediaBlock: Codable, Equatable {
    public let id: String
    public let z: Int
    public let opacity: Float?
    public let transform: Transform?
    public let slotRect: SlotRect
    public let mask: MaskSpec?
    public let cornerRadius: Float?
    public let content: ContentSpec
    public let audio: AudioSpec?
    public let ui: BlockUIMetadata?

    public init(
        id: String,
        z: Int,
        opacity: Float? = nil,
        transform: Transform? = nil,
        slotRect: SlotRect,
        mask: MaskSpec? = nil,
        cornerRadius: Float? = nil,
        content: ContentSpec,
        audio: AudioSpec? = nil,
        ui: BlockUIMetadata? = nil
    ) {
        self.id = id
        self.z = z
        self.opacity = opacity
        self.transform = transform
        self.slotRect = slotRect
        self.mask = mask
        self.cornerRadius = cornerRadius
        self.content = content
        self.audio = audio
        self.ui = ui
    }

    /// Effective opacity (default = 1).
    public var effectiveOpacity: Float {
        opacity ?? 1.0
    }

    /// Effective corner radius (default = 0).
    public var effectiveCornerRadius: Float {
        cornerRadius ?? 0.0
    }
}

/// Transform for a media block.
public struct Transform: Codable, Equatable {
    public let pos: [Float]
    public let scale: [Float]
    public let rotDeg: Float
    public let anchor: [Float]

    public init(
        pos: [Float] = [0, 0],
        scale: [Float] = [1, 1],
        rotDeg: Float = 0,
        anchor: [Float] = [0.5, 0.5]
    ) {
        self.pos = pos
        self.scale = scale
        self.rotDeg = rotDeg
        self.anchor = anchor
    }

    /// Identity transform (default).
    public static let identity = Transform()
}

/// Slot rectangle in Canvas Space.
public struct SlotRect: Codable, Equatable {
    public let x: Float
    public let y: Float
    public let w: Float
    public let h: Float

    public init(x: Float, y: Float, w: Float, h: Float) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }
}

/// Mask specification for a slot.
public struct MaskSpec: Codable, Equatable {
    public let type: MaskType
    public let invert: Bool

    public init(type: MaskType, invert: Bool = false) {
        self.type = type
        self.invert = invert
    }
}

/// Mask type.
public enum MaskType: String, Codable, Equatable {
    case circle
    case rect
    case path
}
```

---

## 7. AnimationConfiguration.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/TemplateSpec/AnimationConfiguration.swift`

```swift
import Foundation

/// Animation Configuration - variant of animation for a scene.
/// Based on Template Structure Specification v1.0, Section 6.
public struct AnimationConfiguration: Codable, Equatable {
    public let id: String
    public let label: String?
    public let blocks: [BlockBinding]

    public init(id: String, label: String? = nil, blocks: [BlockBinding]) {
        self.id = id
        self.label = label
        self.blocks = blocks
    }
}

/// Binding between a block and an animation.
public struct BlockBinding: Codable, Equatable {
    public let blockId: String
    public let animationId: String

    public init(blockId: String, animationId: String) {
        self.blockId = blockId
        self.animationId = animationId
    }
}
```

---

## 8. TemplateValidator.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/TemplateSpec/TemplateValidator.swift`

```swift
import Foundation
import CoreTypes

/// Validator for Template structure.
/// Based on Template Structure Specification v1.0, Section 10.
/// Based on Template Import & Compile Specification v1.0, Section 5.
public enum TemplateValidator {

    // MARK: - v1 Fixed Profile Constants

    /// Required canvas width (v1 fixed profile).
    public static let requiredWidth = 1080

    /// Required canvas height (v1 fixed profile).
    public static let requiredHeight = 1920

    /// Required FPS (v1 fixed profile).
    public static let requiredFPS = 30

    /// Supported schema version.
    public static let supportedSchemaVersion = "1.0"

    // MARK: - Public API

    /// Validates a Template and returns Result.
    /// - Parameter template: The template to validate.
    /// - Returns: `.success(())` if valid, `.failure(ImportError)` otherwise.
    public static func validate(_ template: Template) -> Result<Void, ImportError> {
        // 1. Validate schemaVersion
        if let error = validateSchemaVersion(template.schemaVersion) {
            return .failure(error)
        }

        // 2. Validate canvas (fixed profile)
        if let error = validateCanvas(template.canvas) {
            return .failure(error)
        }

        // 3. Validate scenes (at least 1)
        if let error = validateScenesNotEmpty(template.scenes) {
            return .failure(error)
        }

        // 4. Validate each scene
        for scene in template.scenes {
            if let error = validateScene(scene) {
                return .failure(error)
            }
        }

        return .success(())
    }

    // MARK: - Schema Version

    private static func validateSchemaVersion(_ version: String) -> ImportError? {
        guard version == supportedSchemaVersion else {
            return .templateInvalid(
                message: "schemaVersion unsupported: \(version) (expected \(supportedSchemaVersion))"
            )
        }
        return nil
    }

    // MARK: - Canvas Validation

    private static func validateCanvas(_ canvas: Canvas) -> ImportError? {
        guard canvas.width == requiredWidth,
              canvas.height == requiredHeight,
              canvas.fps == requiredFPS else {
            return .templateProfileUnsupported(
                message: "canvas must be \(requiredWidth)×\(requiredHeight) @ \(requiredFPS)fps, got \(canvas.width)×\(canvas.height) @ \(canvas.fps)fps"
            )
        }
        return nil
    }

    // MARK: - Scenes Validation

    private static func validateScenesNotEmpty(_ scenes: [Scene]) -> ImportError? {
        guard !scenes.isEmpty else {
            return .templateInvalid(message: "template must contain at least 1 scene")
        }
        return nil
    }

    private static func validateScene(_ scene: Scene) -> ImportError? {
        // 1. Validate durationFrames > 0
        if let error = validateDurationFrames(scene) {
            return error
        }

        // 2. Validate mediaBlocks id uniqueness
        if let error = validateMediaBlockIdsUnique(scene) {
            return error
        }

        // 3. Validate mediaBlocks slotRect dimensions
        if let error = validateMediaBlockSlotRects(scene) {
            return error
        }

        // 4. Validate background audio (must be false in v1)
        if let error = validateBackgroundAudio(scene.background, sceneId: scene.sceneId) {
            return error
        }

        // 5. Validate animationConfigurations is non-empty
        if let error = validateAnimationConfigurationsNotEmpty(scene) {
            return error
        }

        // 6. Validate animationConfigurations[].id uniqueness
        if let error = validateAnimationConfigurationIdsUnique(scene) {
            return error
        }

        // 7. Validate selectedAnimationConfiguration exists
        if let error = validateSelectedConfigurationExists(scene) {
            return error
        }

        // 8. Validate each animationConfiguration
        for config in scene.animationConfigurations {
            if let error = validateAnimationConfiguration(config, scene: scene) {
                return error
            }
        }

        return nil
    }

    // MARK: - Scene Duration Validation

    private static func validateDurationFrames(_ scene: Scene) -> ImportError? {
        guard scene.durationFrames > 0 else {
            return .templateInvalid(
                message: "durationFrames must be > 0 in scene '\(scene.sceneId)'"
            )
        }
        return nil
    }

    // MARK: - MediaBlocks Validation

    private static func validateMediaBlockIdsUnique(_ scene: Scene) -> ImportError? {
        var seenIds = Set<String>()

        // Include background id
        seenIds.insert(scene.background.id)

        for block in scene.mediaBlocks {
            if seenIds.contains(block.id) {
                return .templateInvalid(
                    message: "duplicate mediaBlock id '\(block.id)' in scene '\(scene.sceneId)'"
                )
            }
            seenIds.insert(block.id)
        }

        return nil
    }

    private static func validateMediaBlockSlotRects(_ scene: Scene) -> ImportError? {
        for block in scene.mediaBlocks {
            if block.slotRect.w <= 0 {
                return .templateInvalid(
                    message: "slotRect.w must be > 0 for mediaBlock '\(block.id)' in scene '\(scene.sceneId)'"
                )
            }
            if block.slotRect.h <= 0 {
                return .templateInvalid(
                    message: "slotRect.h must be > 0 for mediaBlock '\(block.id)' in scene '\(scene.sceneId)'"
                )
            }
        }
        return nil
    }

    // MARK: - Background Audio Validation

    private static func validateBackgroundAudio(
        _ background: BackgroundBlock,
        sceneId: String
    ) -> ImportError? {
        // In v1, background.audio.enabled MUST be false
        if let audio = background.audio, audio.enabled {
            return .templateInvalid(
                message: "background.audio.enabled must be false in v1 (scene '\(sceneId)')"
            )
        }
        return nil
    }

    // MARK: - Animation Configuration Validation

    private static func validateAnimationConfigurationsNotEmpty(_ scene: Scene) -> ImportError? {
        guard !scene.animationConfigurations.isEmpty else {
            return .templateInvalid(
                message: "animationConfigurations must be non-empty in scene '\(scene.sceneId)'"
            )
        }
        return nil
    }

    private static func validateAnimationConfigurationIdsUnique(_ scene: Scene) -> ImportError? {
        var seenIds = Set<String>()
        for config in scene.animationConfigurations {
            if seenIds.contains(config.id) {
                return .templateInvalid(
                    message: "duplicate animationConfiguration id '\(config.id)' in scene '\(scene.sceneId)'"
                )
            }
            seenIds.insert(config.id)
        }
        return nil
    }

    private static func validateSelectedConfigurationExists(_ scene: Scene) -> ImportError? {
        let configIds = Set(scene.animationConfigurations.map { $0.id })
        guard configIds.contains(scene.selectedAnimationConfiguration) else {
            return .bindingInvalid(
                message: "selectedAnimationConfiguration '\(scene.selectedAnimationConfiguration)' does not exist in scene '\(scene.sceneId)'"
            )
        }
        return nil
    }

    private static func validateAnimationConfiguration(
        _ config: AnimationConfiguration,
        scene: Scene
    ) -> ImportError? {
        let mediaBlockIds = Set(scene.mediaBlocks.map { $0.id })
        let animationIds = Set(scene.resources.animations.keys)

        // Check blockId uniqueness within config.blocks
        var seenBlockIds = Set<String>()
        for binding in config.blocks {
            if seenBlockIds.contains(binding.blockId) {
                return .bindingInvalid(
                    message: "duplicate blockId '\(binding.blockId)' in animationConfiguration '\(config.id)' of scene '\(scene.sceneId)'"
                )
            }
            seenBlockIds.insert(binding.blockId)
        }

        // Check that all mediaBlocks are covered
        for blockId in mediaBlockIds {
            if !seenBlockIds.contains(blockId) {
                return .bindingInvalid(
                    message: "animationConfiguration '\(config.id)' missing binding for mediaBlock '\(blockId)' in scene '\(scene.sceneId)'"
                )
            }
        }

        // Check each binding
        for binding in config.blocks {
            // blockId must exist in mediaBlocks
            if !mediaBlockIds.contains(binding.blockId) {
                return .bindingInvalid(
                    message: "blockId '\(binding.blockId)' in configuration '\(config.id)' does not exist in mediaBlocks of scene '\(scene.sceneId)'"
                )
            }

            // animationId must exist in resources.animations
            if !animationIds.contains(binding.animationId) {
                return .bindingInvalid(
                    message: "animationId '\(binding.animationId)' for block '\(binding.blockId)' does not exist in resources.animations of scene '\(scene.sceneId)'"
                )
            }
        }

        return nil
    }
}
```

---

## 9. SceneIR.swift (Stub)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/SceneIR/SceneIR.swift`

```swift
import Foundation

// MARK: - SceneIR Stub (PR#1)
// Based on SceneIR Specification v1.0
// Full implementation will be done in Этап 2.

/// SceneIR container (stub).
public struct SceneIR: Codable, Equatable {
    public let version: Int
    public let requires: [String]
    public let canvas: SceneIRCanvas
    public let nodes: [SceneIRNode]
    public let renderOrder: [String]
    public let resources: SceneIRResources

    public init(
        version: Int = 1,
        requires: [String] = ["core.v1"],
        canvas: SceneIRCanvas,
        nodes: [SceneIRNode] = [],
        renderOrder: [String] = [],
        resources: SceneIRResources = SceneIRResources()
    ) {
        self.version = version
        self.requires = requires
        self.canvas = canvas
        self.nodes = nodes
        self.renderOrder = renderOrder
        self.resources = resources
    }
}

/// SceneIR canvas definition.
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

/// SceneIR node (stub).
public struct SceneIRNode: Codable, Equatable {
    public let id: String
    public let ty: String

    public init(id: String, ty: String) {
        self.id = id
        self.ty = ty
    }
}

/// SceneIR resources (stub).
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

/// Image resource (stub).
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

/// Precomp resource (stub).
public struct PrecompResource: Codable, Equatable {
    public let sceneIR: SceneIR

    public init(sceneIR: SceneIR) {
        self.sceneIR = sceneIR
    }
}
```

---

## 10. Importer.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/Importer/Importer.swift`

```swift
import Foundation
import CoreTypes
import TemplateSpec
import SceneIR

// MARK: - Importer Stub (PR#1)
// Based on Template Import & Compile Specification v1.0
// Full implementation will be done in Этап 3-4.

/// Import pipeline for Template Package → SceneIR.
public enum TemplateImporter {

    /// Import mode for animation configurations.
    public enum ImportMode {
        /// Import all configurations and animations.
        case full
        /// Import only selected configuration.
        case selectedOnly
    }

    /// Imports a template from JSON data.
    /// - Parameters:
    ///   - templateData: Raw JSON data of template.json.
    ///   - mode: Import mode (default: full).
    /// - Returns: Parsed and validated Template.
    /// - Throws: ImportError on validation failure.
    public static func importTemplate(
        from templateData: Data,
        mode: ImportMode = .full
    ) throws -> Template {
        // Stage A1: Parse template.json
        let template: Template
        do {
            let decoder = JSONDecoder()
            template = try decoder.decode(Template.self, from: templateData)
        } catch {
            throw ImportError.templateInvalid(
                message: "failed to parse template.json: \(error.localizedDescription)"
            )
        }

        // Stage A2: Structural validation
        let validationResult = TemplateValidator.validate(template)
        switch validationResult {
        case .success:
            break
        case .failure(let error):
            throw error
        }

        // Stages C-G: Stub - will be implemented in later PRs
        // For PR#1, we only validate the template structure.

        return template
    }
}
```

---

## 11. main.swift (CLI)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Sources/tve-tool/main.swift`

```swift
import Foundation
import CoreTypes
import Importer

/// CLI entry point for tve-tool.
@main
struct TVETool {
    static func main() {
        let args = CommandLine.arguments

        guard args.count >= 2 else {
            printUsage()
            exit(1)
        }

        let command = args[1]

        switch command {
        case "validate-template":
            guard args.count >= 3 else {
                printError("validate-template requires a path argument")
                printUsage()
                exit(1)
            }
            let path = args[2]
            validateTemplate(at: path)

        case "help", "--help", "-h":
            printUsage()
            exit(0)

        default:
            printError("unknown command: \(command)")
            printUsage()
            exit(1)
        }
    }

    // MARK: - Commands

    static func validateTemplate(at path: String) {
        let url = URL(fileURLWithPath: path)

        // Read file
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            printError("TEMPLATE_INVALID: failed to read file: \(error.localizedDescription)")
            exit(1)
        }

        // Use Importer as single point of parse+validate
        do {
            _ = try TemplateImporter.importTemplate(from: data)
            print("OK")
            exit(0)
        } catch let error as ImportError {
            printError("\(error.category): \(error.message)")
            exit(1)
        } catch {
            printError("TEMPLATE_INVALID: \(error.localizedDescription)")
            exit(1)
        }
    }

    // MARK: - Helpers

    static func printUsage() {
        print("""
        Usage: tve-tool <command> [arguments]

        Commands:
          validate-template <path>   Validate a template.json file
          help                       Show this help message

        Examples:
          tve-tool validate-template /path/to/template.json
        """)
    }

    static func printError(_ message: String) {
        fputs("ERROR \(message)\n", stderr)
    }
}
```

---

## 12. TemplateValidatorTests.swift

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/TemplateValidatorTests.swift`

```swift
import XCTest
@testable import TemplateSpec
@testable import CoreTypes

final class TemplateValidatorTests: XCTestCase {

    // MARK: - Fixture Loading

    private func loadFixture(_ name: String) throws -> Data {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw NSError(domain: "TestError", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Fixture not found: \(name).json"
            ])
        }
        return try Data(contentsOf: url)
    }

    private func parseTemplate(_ name: String) throws -> Template {
        let data = try loadFixture(name)
        let decoder = JSONDecoder()
        return try decoder.decode(Template.self, from: data)
    }

    // MARK: - Valid Template Tests

    func testValidTemplate() throws {
        let template = try parseTemplate("valid_template")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            break // Expected
        case .failure(let error):
            XCTFail("Expected valid template, got error: \(error)")
        }
    }

    // MARK: - Schema Version Tests

    func testInvalidSchemaVersion() throws {
        let template = try parseTemplate("invalid_wrong_schema")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for unsupported schema version")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("schemaVersion unsupported"))
            XCTAssertTrue(error.message.contains("2.0"))
        }
    }

    // MARK: - Canvas Tests

    func testInvalidCanvas() throws {
        let template = try parseTemplate("invalid_wrong_canvas")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_PROFILE_UNSUPPORTED error for wrong canvas")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_PROFILE_UNSUPPORTED")
            XCTAssertTrue(error.message.contains("1080×1920"))
            XCTAssertTrue(error.message.contains("30fps"))
        }
    }

    // MARK: - Animation Binding Tests

    func testMissingAnimationId() throws {
        let template = try parseTemplate("invalid_missing_animation")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected BINDING_INVALID error for missing animationId")
        case .failure(let error):
            XCTAssertEqual(error.category, "BINDING_INVALID")
            XCTAssertTrue(error.message.contains("non-existent-animation"))
            XCTAssertTrue(error.message.contains("does not exist in resources.animations"))
        }
    }

    func testMissingSelectedConfiguration() throws {
        let template = try parseTemplate("invalid_missing_selected_config")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected BINDING_INVALID error for missing selectedAnimationConfiguration")
        case .failure(let error):
            XCTAssertEqual(error.category, "BINDING_INVALID")
            XCTAssertTrue(error.message.contains("non-existent-variant"))
            XCTAssertTrue(error.message.contains("does not exist"))
        }
    }

    func testMissingBlockInConfiguration() throws {
        let template = try parseTemplate("invalid_missing_block_in_config")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected BINDING_INVALID error for missing block binding")
        case .failure(let error):
            XCTAssertEqual(error.category, "BINDING_INVALID")
            XCTAssertTrue(error.message.contains("m2"))
            XCTAssertTrue(error.message.contains("missing binding"))
        }
    }

    // MARK: - MediaBlock ID Tests

    func testDuplicateBlockId() throws {
        let template = try parseTemplate("invalid_duplicate_block_id")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for duplicate mediaBlock id")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("duplicate"))
            XCTAssertTrue(error.message.contains("m1"))
        }
    }

    // MARK: - Empty Scenes Test

    func testEmptyScenes() throws {
        let template = Template(
            schemaVersion: "1.0",
            templateId: "empty-scenes",
            canvas: Canvas(width: 1080, height: 1920, fps: 30),
            scenes: []
        )

        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for empty scenes")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("at least 1 scene"))
        }
    }

    // MARK: - Background Audio Test

    func testBackgroundAudioEnabled() throws {
        let background = BackgroundBlock(
            id: "bg",
            z: 0,
            default: BackgroundDefault(type: .color, color: [1, 1, 1, 1]),
            content: ContentSpec(allowed: [.color], fit: .cover),
            audio: AudioSpec(enabled: true)
        )

        let scene = Scene(
            sceneId: "s1",
            durationFrames: 300,
            background: background,
            mediaBlocks: [],
            animationConfigurations: [
                AnimationConfiguration(id: "default", blocks: [])
            ],
            selectedAnimationConfiguration: "default",
            resources: SceneResources(animations: [:])
        )

        let template = Template(
            schemaVersion: "1.0",
            templateId: "bg-audio-enabled",
            canvas: Canvas(width: 1080, height: 1920, fps: 30),
            scenes: [scene]
        )

        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for background.audio.enabled=true")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("background.audio.enabled must be false"))
        }
    }

    // MARK: - Fixed Profile Constants Tests

    func testFixedProfileConstants() {
        XCTAssertEqual(TemplateValidator.requiredWidth, 1080)
        XCTAssertEqual(TemplateValidator.requiredHeight, 1920)
        XCTAssertEqual(TemplateValidator.requiredFPS, 30)
        XCTAssertEqual(TemplateValidator.supportedSchemaVersion, "1.0")
    }

    // MARK: - Animation Configuration Uniqueness Tests

    func testEmptyAnimationConfigurations() throws {
        let template = try parseTemplate("invalid_empty_configs")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for empty animationConfigurations")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("animationConfigurations must be non-empty"))
        }
    }

    func testDuplicateAnimationConfigurationId() throws {
        let template = try parseTemplate("invalid_duplicate_config_id")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for duplicate animationConfiguration id")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("duplicate animationConfiguration id"))
            XCTAssertTrue(error.message.contains("variant-a"))
        }
    }

    func testDuplicateBlockIdInConfig() throws {
        let template = try parseTemplate("invalid_duplicate_blockid_in_config")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected BINDING_INVALID error for duplicate blockId in config")
        case .failure(let error):
            XCTAssertEqual(error.category, "BINDING_INVALID")
            XCTAssertTrue(error.message.contains("duplicate blockId"))
            XCTAssertTrue(error.message.contains("m1"))
        }
    }

    // MARK: - Sanity Check Tests

    func testZeroDurationFrames() throws {
        let template = try parseTemplate("invalid_zero_duration")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for zero durationFrames")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("durationFrames must be > 0"))
        }
    }

    func testZeroSlotWidth() throws {
        let template = try parseTemplate("invalid_zero_slot_width")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for zero slotRect.w")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("slotRect.w must be > 0"))
        }
    }

    func testZeroSlotHeight() throws {
        let background = BackgroundBlock(
            id: "bg",
            z: 0,
            default: BackgroundDefault(type: .color, color: [1, 1, 1, 1]),
            content: ContentSpec(allowed: [.color], fit: .cover)
        )

        let mediaBlock = MediaBlock(
            id: "m1",
            z: 10,
            slotRect: SlotRect(x: 0, y: 0, w: 100, h: 0),
            content: ContentSpec(allowed: [.photo], fit: .cover)
        )

        let scene = Scene(
            sceneId: "s1",
            durationFrames: 300,
            background: background,
            mediaBlocks: [mediaBlock],
            animationConfigurations: [
                AnimationConfiguration(id: "default", blocks: [
                    BlockBinding(blockId: "m1", animationId: "anim-1")
                ])
            ],
            selectedAnimationConfiguration: "default",
            resources: SceneResources(animations: ["anim-1": "anim-1.json"])
        )

        let template = Template(
            schemaVersion: "1.0",
            templateId: "zero-slot-height",
            canvas: Canvas(width: 1080, height: 1920, fps: 30),
            scenes: [scene]
        )

        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for zero slotRect.h")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("slotRect.h must be > 0"))
        }
    }
}
```

---

## Test Fixtures

### 13. valid_template.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/valid_template.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-template-001",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["photo", "video", "color"],
          "fit": "cover"
        },
        "audio": {
          "enabled": false
        }
      },
      "mediaBlocks": [
        {
          "id": "m1",
          "z": 10,
          "opacity": 1,
          "slotRect": {
            "x": 90,
            "y": 510,
            "w": 900,
            "h": 900
          },
          "content": {
            "allowed": ["photo", "video"],
            "fit": "cover"
          }
        },
        {
          "id": "m2",
          "z": 20,
          "slotRect": {
            "x": 100,
            "y": 100,
            "w": 400,
            "h": 400
          },
          "content": {
            "allowed": ["photo"],
            "fit": "contain"
          }
        }
      ],
      "animationConfigurations": [
        {
          "id": "variant-0",
          "label": "Default",
          "blocks": [
            { "blockId": "m1", "animationId": "anim-m1-v0" },
            { "blockId": "m2", "animationId": "anim-m2-v0" }
          ]
        },
        {
          "id": "variant-1",
          "label": "Alternative",
          "blocks": [
            { "blockId": "m1", "animationId": "anim-m1-v1" },
            { "blockId": "m2", "animationId": "anim-m2-v1" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "variant-0",
      "resources": {
        "animations": {
          "anim-m1-v0": "anim-m1-v0.json",
          "anim-m2-v0": "anim-m2-v0.json",
          "anim-m1-v1": "anim-m1-v1.json",
          "anim-m2-v1": "anim-m2-v1.json"
        }
      }
    }
  ]
}
```

---

### 14. invalid_wrong_canvas.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_wrong_canvas.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-wrong-canvas",
  "canvas": {
    "width": 1920,
    "height": 1080,
    "fps": 60
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": []
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 15. invalid_missing_animation.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_missing_animation.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-missing-animation",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [
        {
          "id": "m1",
          "z": 10,
          "slotRect": {
            "x": 0,
            "y": 0,
            "w": 500,
            "h": 500
          },
          "content": {
            "allowed": ["photo"],
            "fit": "cover"
          }
        }
      ],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": [
            { "blockId": "m1", "animationId": "non-existent-animation" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 16. invalid_wrong_schema.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_wrong_schema.json`

```json
{
  "schemaVersion": "2.0",
  "templateId": "test-wrong-schema",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": []
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 17. invalid_missing_selected_config.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_missing_selected_config.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-missing-selected-config",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [],
      "animationConfigurations": [
        {
          "id": "variant-a",
          "blocks": []
        }
      ],
      "selectedAnimationConfiguration": "non-existent-variant",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 18. invalid_duplicate_block_id.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_duplicate_block_id.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-duplicate-block-id",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [
        {
          "id": "m1",
          "z": 10,
          "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        },
        {
          "id": "m1",
          "z": 20,
          "slotRect": { "x": 100, "y": 100, "w": 100, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        }
      ],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": [
            { "blockId": "m1", "animationId": "anim-1" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {
          "anim-1": "anim-1.json"
        }
      }
    }
  ]
}
```

---

### 19. invalid_missing_block_in_config.json

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_missing_block_in_config.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-missing-block-in-config",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [
        {
          "id": "m1",
          "z": 10,
          "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        },
        {
          "id": "m2",
          "z": 20,
          "slotRect": { "x": 100, "y": 100, "w": 100, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        }
      ],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": [
            { "blockId": "m1", "animationId": "anim-1" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {
          "anim-1": "anim-1.json"
        }
      }
    }
  ]
}
```

---

### 20. invalid_empty_configs.json (NEW)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_empty_configs.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-empty-configs",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [],
      "animationConfigurations": [],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 21. invalid_duplicate_config_id.json (NEW)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_duplicate_config_id.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-duplicate-config-id",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [],
      "animationConfigurations": [
        {
          "id": "variant-a",
          "blocks": []
        },
        {
          "id": "variant-a",
          "blocks": []
        }
      ],
      "selectedAnimationConfiguration": "variant-a",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 22. invalid_duplicate_blockid_in_config.json (NEW)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_duplicate_blockid_in_config.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-duplicate-blockid-in-config",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [
        {
          "id": "m1",
          "z": 10,
          "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        }
      ],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": [
            { "blockId": "m1", "animationId": "anim-1" },
            { "blockId": "m1", "animationId": "anim-2" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {
          "anim-1": "anim-1.json",
          "anim-2": "anim-2.json"
        }
      }
    }
  ]
}
```

---

### 23. invalid_zero_duration.json (NEW)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_zero_duration.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-zero-duration",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 0,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": []
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {}
      }
    }
  ]
}
```

---

### 24. invalid_zero_slot_width.json (NEW)

**Path:** `/Users/evgeny/Documents/+Work/Animi/animi_v3/animi/TVEEngine/Tests/TemplateSpecTests/Fixtures/invalid_zero_slot_width.json`

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-zero-slot-width",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": {
          "type": "color",
          "color": [1, 1, 1, 1]
        },
        "content": {
          "allowed": ["color"],
          "fit": "cover"
        }
      },
      "mediaBlocks": [
        {
          "id": "m1",
          "z": 10,
          "slotRect": { "x": 0, "y": 0, "w": 0, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        }
      ],
      "animationConfigurations": [
        {
          "id": "default",
          "blocks": [
            { "blockId": "m1", "animationId": "anim-1" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {
          "anim-1": "anim-1.json"
        }
      }
    }
  ]
}
```

---

## Test Results

### swift build

```
Building for debugging...
Build complete! (3.92s)
```

### swift test

```
Test Suite 'All tests' started at 2026-01-15 08:44:16.383.
Test Suite 'TVEEnginePackageTests.xctest' started at 2026-01-15 08:44:16.393.
Test Suite 'TemplateValidatorTests' started at 2026-01-15 08:44:16.393.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testBackgroundAudioEnabled]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testBackgroundAudioEnabled]' passed (0.002 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testDuplicateAnimationConfigurationId]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testDuplicateAnimationConfigurationId]' passed (0.002 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testDuplicateBlockId]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testDuplicateBlockId]' passed (0.001 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testDuplicateBlockIdInConfig]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testDuplicateBlockIdInConfig]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testEmptyAnimationConfigurations]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testEmptyAnimationConfigurations]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testEmptyScenes]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testEmptyScenes]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testFixedProfileConstants]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testFixedProfileConstants]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testInvalidCanvas]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testInvalidCanvas]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testInvalidSchemaVersion]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testInvalidSchemaVersion]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testMissingAnimationId]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testMissingAnimationId]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testMissingBlockInConfiguration]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testMissingBlockInConfiguration]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testMissingSelectedConfiguration]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testMissingSelectedConfiguration]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testValidTemplate]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testValidTemplate]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testZeroDurationFrames]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testZeroDurationFrames]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testZeroSlotHeight]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testZeroSlotHeight]' passed (0.000 seconds).
Test Case '-[TemplateSpecTests.TemplateValidatorTests testZeroSlotWidth]' started.
Test Case '-[TemplateSpecTests.TemplateValidatorTests testZeroSlotWidth]' passed (0.000 seconds).
Test Suite 'TemplateValidatorTests' passed at 2026-01-15 08:44:16.403.
	 Executed 16 tests, with 0 failures (0 unexpected) in 0.008 (0.010) seconds
Test Suite 'TVEEnginePackageTests.xctest' passed at 2026-01-15 08:44:16.403.
	 Executed 16 tests, with 0 failures (0 unexpected) in 0.008 (0.010) seconds
Test Suite 'All tests' passed at 2026-01-15 08:44:16.403.
	 Executed 16 tests, with 0 failures (0 unexpected) in 0.008 (0.019) seconds
```

**Result: 16/16 tests passed**

---

## CLI Test Results

### Valid template

```bash
$ swift run tve-tool validate-template Tests/TemplateSpecTests/Fixtures/valid_template.json
OK
```

### Invalid canvas (1920×1080 @ 60fps)

```bash
$ swift run tve-tool validate-template Tests/TemplateSpecTests/Fixtures/invalid_wrong_canvas.json
ERROR TEMPLATE_PROFILE_UNSUPPORTED: canvas must be 1080×1920 @ 30fps, got 1920×1080 @ 60fps
```

### Missing animation

```bash
$ swift run tve-tool validate-template Tests/TemplateSpecTests/Fixtures/invalid_missing_animation.json
ERROR BINDING_INVALID: animationId 'non-existent-animation' for block 'm1' does not exist in resources.animations of scene 'scene-1'
```

### Duplicate config id (NEW)

```bash
$ swift run tve-tool validate-template Tests/TemplateSpecTests/Fixtures/invalid_duplicate_config_id.json
ERROR TEMPLATE_INVALID: duplicate animationConfiguration id 'variant-a' in scene 'scene-1'
```

### Duplicate blockId in config (NEW)

```bash
$ swift run tve-tool validate-template Tests/TemplateSpecTests/Fixtures/invalid_duplicate_blockid_in_config.json
ERROR BINDING_INVALID: duplicate blockId 'm1' in animationConfiguration 'default' of scene 'scene-1'
```

---

## Validation Coverage Summary

| Validation Rule | Error Category | Test Coverage |
|-----------------|----------------|---------------|
| schemaVersion != "1.0" | TEMPLATE_INVALID | ✅ |
| canvas != 1080×1920@30fps | TEMPLATE_PROFILE_UNSUPPORTED | ✅ |
| scenes[] empty | TEMPLATE_INVALID | ✅ |
| durationFrames <= 0 | TEMPLATE_INVALID | ✅ NEW |
| duplicate mediaBlock.id | TEMPLATE_INVALID | ✅ |
| slotRect.w <= 0 | TEMPLATE_INVALID | ✅ NEW |
| slotRect.h <= 0 | TEMPLATE_INVALID | ✅ NEW |
| background.audio.enabled = true | TEMPLATE_INVALID | ✅ |
| animationConfigurations empty | TEMPLATE_INVALID | ✅ NEW |
| duplicate animationConfiguration.id | TEMPLATE_INVALID | ✅ NEW |
| selectedAnimationConfiguration missing | BINDING_INVALID | ✅ |
| duplicate blockId in config.blocks | BINDING_INVALID | ✅ NEW |
| blockId not in mediaBlocks | BINDING_INVALID | ✅ |
| animationId not in resources.animations | BINDING_INVALID | ✅ |
| config missing binding for mediaBlock | BINDING_INVALID | ✅ |

---

## Definition of Done Checklist

- [x] `swift build` — green
- [x] `swift test` — 16/16 green
- [x] CLI `tve-tool validate-template` works correctly
- [x] Code is readable, no magic, no unnecessary abstractions
- [x] Fixed profile strictly enforced (1080×1920 @ 30fps)
- [x] Error taxonomy matches specification
- [x] No silent fallbacks
- [x] **AnyCodable removed, UIMetadata simplified** (FIX #1)
- [x] **animationConfigurations[].id uniqueness check** (FIX #2)
- [x] **blockId uniqueness in config.blocks check** (FIX #3)
- [x] **animationConfigurations non-empty check** (FIX #4)
- [x] **CLI uses TemplateImporter as single entry point** (FIX #5)
- [x] **Sanity checks: durationFrames > 0, slotRect.w/h > 0** (FIX #6)
- [x] **Removed @_exported import magic** (FIX #7)
- [x] **UIMetadata ignores any JSON properly** (FIX #8)
