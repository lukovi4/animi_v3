import Foundation
import CoreTypes
import TemplateSpec
import SceneIR

// MARK: - TemplateBundleImporter

/// PR#26: Production API for compiling template bundles to SceneIR.
/// Single entry point for CLI and programmatic use.
public enum TemplateBundleImporter {

    /// Compiles a template bundle folder into SceneIR.
    ///
    /// Pipeline:
    /// 1. Load template.json from bundle root
    /// 2. Validate template structure
    /// 3. Load and validate images (if declared)
    /// 4. Load, validate, and compile Lottie animations
    /// 5. Compile template + resources into SceneIR
    /// 6. Validate resulting SceneIR
    ///
    /// - Parameters:
    ///   - bundleURL: Path to bundle folder containing template.json and resources.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    /// - Returns: Compiled SceneIR.
    /// - Throws: ImportError on any failure.
    public static func compileSceneIR(
        bundleURL: URL,
        sceneId: String? = nil
    ) throws -> SceneIR {
        // 1. Load template.json
        let template: Template
        switch TemplateBundleLoader.loadTemplate(bundleURL: bundleURL) {
        case .success(let t):
            template = t
        case .failure(let error):
            throw error
        }

        // 2. Validate template
        switch TemplateValidator.validate(template) {
        case .success:
            break
        case .failure(let error):
            throw error
        }

        // 3. Select scene
        let scene: Scene
        if let sceneId = sceneId {
            guard let s = template.scenes.first(where: { $0.sceneId == sceneId }) else {
                throw ImportError.templateInvalid(
                    message: "Scene '\(sceneId)' not found in template"
                )
            }
            scene = s
        } else {
            guard let s = template.scenes.first else {
                throw ImportError.templateInvalid(
                    message: "Template must have at least one scene"
                )
            }
            scene = s
        }

        // 4. Resolve resources (images + animations)
        let resources: TemplateBundleLoader.ResolvedResources
        switch TemplateBundleLoader.resolveResources(scene: scene, bundleURL: bundleURL) {
        case .success(let r):
            resources = r
        case .failure(let error):
            throw error
        }

        // 5. Compile template -> SceneIR
        let sceneIR: SceneIR
        switch TemplateToSceneIRCompiler.compile(
            template: template,
            sceneId: sceneId,
            compiledAnimations: resources.animations,
            loadedImages: resources.images
        ) {
        case .success(let s):
            sceneIR = s
        case .failure(let error):
            throw error
        }

        // 6. Validate SceneIR
        switch SceneIRValidator.validate(sceneIR) {
        case .success:
            break
        case .failure(let error):
            throw error
        }

        return sceneIR
    }
}
