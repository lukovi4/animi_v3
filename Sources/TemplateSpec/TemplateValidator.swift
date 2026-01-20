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

    /// PR#20-fixup2: durationFrames contract validation
    /// Rule: durationFrames = frameCount (number of frames, out is exclusive)
    /// - durationFrames >= 1 (at least one frame)
    /// - SceneIR nodes use in=0, out=durationFrames
    /// - SceneIR validator requires in < out, so durationFrames >= 1 guarantees validity
    private static func validateDurationFrames(_ scene: Scene) -> ImportError? {
        guard scene.durationFrames >= 1 else {
            return .templateInvalid(
                message: "durationFrames must be >= 1 in scene '\(scene.sceneId)'"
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
            // PR#25: cornerRadius must be >= 0 (nil is ok, means 0)
            if let cr = block.cornerRadius, cr < 0 {
                return .templateInvalid(
                    message: "cornerRadius must be >= 0 for mediaBlock '\(block.id)' in scene '\(scene.sceneId)'"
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
