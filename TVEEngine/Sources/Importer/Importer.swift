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

    /// Compiles a template into SceneIR skeleton.
    /// - Parameters:
    ///   - templateData: Raw JSON data of template.json.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    /// - Returns: Valid SceneIR.
    /// - Throws: ImportError on validation or compilation failure.
    public static func compileSceneIR(
        from templateData: Data,
        sceneId: String? = nil
    ) throws -> SceneIR {
        // 1. Import and validate template
        let template = try importTemplate(from: templateData)

        // 2. Compile to SceneIR skeleton
        // PR#20-fixup: Use Result API
        let sceneIR: SceneIR
        let compileResult = TemplateToSceneIRCompiler.compile(
            template: template,
            sceneId: sceneId
        )
        switch compileResult {
        case .success(let compiled):
            sceneIR = compiled
        case .failure(let error):
            throw error
        }

        // 3. Validate resulting SceneIR
        let validationResult = SceneIRValidator.validate(sceneIR)
        switch validationResult {
        case .success:
            break
        case .failure(let error):
            throw error
        }

        return sceneIR
    }
}
