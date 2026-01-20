import Foundation
import CoreTypes
import TemplateSpec
import SceneIR
import LottieImport

// MARK: - TemplateSmokeRunner

/// Runs template bundles through the full TVEEngine pipeline and reports results.
/// PR#20: Template bundle = template.json + images/ + animations/ (Lottie)
public struct TemplateSmokeRunner {

    // MARK: - Types

    /// Stage where processing stopped
    /// PR#21: Added loadImage stage between templateValidate and loadAnimation
    public enum Stage: String, Codable {
        case decode = "decode"
        case templateValidate = "template_validate"
        case loadImage = "load_image"  // PR#21
        case loadAnimation = "load_animation"
        case lottieValidate = "lottie_validate"
        case lottieCompile = "lottie_compile"
        case compile = "compile"
        case sceneIRValidate = "sceneir_validate"
        case success = "success"
    }

    /// Result of running a single template through the pipeline
    public struct TestResult {
        public let folder: String
        public let expected: String  // "PASS" or "FAIL"
        public let stage: Stage
        public let errorCategory: String?
        public let errorMessage: String?

        public var passed: Bool {
            if expected == "PASS" {
                return stage == .success
            } else {
                return stage != .success
            }
        }

        public var actual: String {
            return stage == .success ? "PASS" : "FAIL"
        }

        public init(
            folder: String,
            expected: String,
            stage: Stage,
            errorCategory: String? = nil,
            errorMessage: String? = nil
        ) {
            self.folder = folder
            self.expected = expected
            self.stage = stage
            self.errorCategory = errorCategory
            self.errorMessage = errorMessage
        }
    }

    /// Detailed result with pipeline artifacts for Inspector UI
    public struct DetailedResult {
        public let testResult: TestResult

        /// Decoded Template (nil if decode failed)
        public let template: Template?

        /// Compiled SceneIR (nil if compile failed)
        public let sceneIR: SceneIR?

        /// Canonicalized SceneIR as pretty-printed JSON (nil if compile/encode failed)
        public let sceneIRJson: String?

        /// Compiled Lottie animations (animationId -> SceneIR)
        public let compiledAnimations: [String: SceneIR]

        /// PR#21: Loaded images metadata (imageId -> ImageInfo)
        public let loadedImages: [String: ImageInfo]

        // MARK: - Node Tree Helpers (for Inspector UI)

        /// Index of nodes by id for quick lookup
        public var nodeIndex: [String: SceneIRNode] {
            guard let nodes = sceneIR?.nodes else { return [:] }
            return Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        }

        /// Children grouped by parent id (nil key = root nodes)
        public var childrenByParent: [String?: [SceneIRNode]] {
            guard let nodes = sceneIR?.nodes else { return [:] }
            return Dictionary(grouping: nodes, by: { $0.parent })
        }

        /// Root nodes (nodes with no parent)
        public var rootNodes: [SceneIRNode] {
            childrenByParent[nil] ?? []
        }

        public init(
            testResult: TestResult,
            template: Template? = nil,
            sceneIR: SceneIR? = nil,
            sceneIRJson: String? = nil,
            compiledAnimations: [String: SceneIR] = [:],
            loadedImages: [String: ImageInfo] = [:]
        ) {
            self.testResult = testResult
            self.template = template
            self.sceneIR = sceneIR
            self.sceneIRJson = sceneIRJson
            self.compiledAnimations = compiledAnimations
            self.loadedImages = loadedImages
        }
    }

    // MARK: - Manifest

    public struct ManifestEntry: Codable {
        public let folder: String
        public let expect: String
        public let note: String?

        public init(folder: String, expect: String, note: String? = nil) {
            self.folder = folder
            self.expect = expect
            self.note = note
        }
    }

    public struct Manifest: Codable {
        public let inputs: [ManifestEntry]

        public init(inputs: [ManifestEntry]) {
            self.inputs = inputs
        }
    }

    // MARK: - Public API

    /// Run smoke tests on all template folders listed in manifest
    /// - Parameters:
    ///   - manifestData: JSON data of manifest.json
    ///   - loadFile: Closure that loads file data by path (relative to RealInputs)
    /// - Returns: Array of test results
    public static func runAll(
        manifestData: Data,
        loadFile: (String) throws -> Data
    ) -> [TestResult] {
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return [TestResult(
                folder: "manifest.json",
                expected: "LOAD",
                stage: .decode,
                errorCategory: "MANIFEST_ERROR",
                errorMessage: "Could not decode manifest.json"
            )]
        }

        return manifest.inputs.map { entry in
            runSingle(folder: entry.folder, expect: entry.expect, loadFile: loadFile)
        }
    }

    /// Run smoke test on a single template folder through the full pipeline
    /// - Parameters:
    ///   - folder: Template folder name
    ///   - expect: Expected result ("PASS" or "FAIL")
    ///   - loadFile: Closure that loads file data by path
    /// - Returns: Test result with stage and error info
    public static func runSingle(
        folder: String,
        expect: String,
        loadFile: (String) throws -> Data
    ) -> TestResult {
        // Step 1: Load template.json
        let templatePath = "\(folder)/template.json"
        let templateData: Data
        do {
            templateData = try loadFile(templatePath)
        } catch {
            return TestResult(
                folder: folder,
                expected: expect,
                stage: .decode,
                errorCategory: "FILE_ERROR",
                errorMessage: "Could not load \(templatePath): \(error.localizedDescription)"
            )
        }

        // Step 2: Decode Template
        let template: Template
        do {
            template = try JSONDecoder().decode(Template.self, from: templateData)
        } catch {
            return TestResult(
                folder: folder,
                expected: expect,
                stage: .decode,
                errorCategory: "DECODE_ERROR",
                errorMessage: "\(error)"
            )
        }

        // Step 3: Validate Template
        let templateValidation = TemplateValidator.validate(template)
        switch templateValidation {
        case .success:
            break
        case .failure(let error):
            return TestResult(
                folder: folder,
                expected: expect,
                stage: .templateValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
        }

        // Get first scene (or selected scene)
        guard let scene = template.scenes.first else {
            return TestResult(
                folder: folder,
                expected: expect,
                stage: .templateValidate,
                errorCategory: "TEMPLATE_INVALID",
                errorMessage: "Template must have at least one scene"
            )
        }

        // Step 3.5 (PR#21-fixup): Load and validate all referenced images
        var loadedImages: [String: ImageInfo] = [:]
        if let images = scene.resources.images {
            for (imageId, filename) in images {
                let imagePath = "\(folder)/images/\(filename)"

                // Load image file
                let imageData: Data
                do {
                    imageData = try loadFile(imagePath)
                } catch {
                    return TestResult(
                        folder: folder,
                        expected: expect,
                        stage: .loadImage,
                        errorCategory: ImportError.resourceMissing(message: "").category,
                        errorMessage: "Image '\(imageId)' not found at \(imagePath)"
                    )
                }

                // Validate image and extract dimensions
                // PR#26: Use shared validation from TemplateBundleLoader
                let validationResult = TemplateBundleLoader.validateAndExtractImageInfo(
                    data: imageData,
                    filename: filename,
                    imagePath: imagePath
                )
                switch validationResult {
                case .success(let imageInfo):
                    loadedImages[imageId] = imageInfo
                case .failure(let error):
                    return TestResult(
                        folder: folder,
                        expected: expect,
                        stage: .loadImage,
                        errorCategory: error.category,
                        errorMessage: error.message
                    )
                }
            }
        }

        // Step 4: Load and compile all referenced Lottie animations
        var compiledAnimations: [String: SceneIR] = [:]

        for (animationId, filename) in scene.resources.animations {
            let animationPath = "\(folder)/animations/\(filename)"

            // Load Lottie file
            let lottieData: Data
            do {
                lottieData = try loadFile(animationPath)
            } catch {
                return TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .loadAnimation,
                    errorCategory: ImportError.animationMissing(message: "").category,
                    errorMessage: "Animation '\(animationId)' not found at \(animationPath)"
                )
            }

            // Decode Lottie
            let lottie: LottieAnimation
            do {
                lottie = try JSONDecoder().decode(LottieAnimation.self, from: lottieData)
            } catch {
                return TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .loadAnimation,
                    errorCategory: ImportError.animationInvalid(message: "").category,
                    errorMessage: "Animation '\(animationId)' decode failed: \(error)"
                )
            }

            // Validate Lottie
            let lottieValidation = LottieValidator.validate(lottie)
            switch lottieValidation {
            case .success:
                break
            case .failure(let error):
                return TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .lottieValidate,
                    errorCategory: error.category,
                    errorMessage: "Animation '\(animationId)': \(error.message)"
                )
            }

            // Compile Lottie → SceneIR
            let compileResult = LottieToSceneIRCompiler.compile(lottie)
            switch compileResult {
            case .success(let sceneIR):
                compiledAnimations[animationId] = sceneIR
            case .failure(let error):
                return TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .lottieCompile,
                    errorCategory: error.category,
                    errorMessage: "Animation '\(animationId)': \(error.message)"
                )
            }
        }

        // Step 5: Compile Template → SceneIR with embedded animations and images
        // PR#20-fixup: Use Result API instead of throws
        // PR#21-fixup: Pass loadedImages to compiler
        let sceneIR: SceneIR
        let compileTemplateResult = TemplateToSceneIRCompiler.compile(
            template: template,
            compiledAnimations: compiledAnimations,
            loadedImages: loadedImages
        )
        switch compileTemplateResult {
        case .success(let compiled):
            sceneIR = compiled
        case .failure(let error):
            return TestResult(
                folder: folder,
                expected: expect,
                stage: .compile,
                errorCategory: error.category,
                errorMessage: error.message
            )
        }

        // Step 6: Validate SceneIR
        let sceneIRValidation = SceneIRValidator.validate(sceneIR)
        switch sceneIRValidation {
        case .success:
            break
        case .failure(let error):
            return TestResult(
                folder: folder,
                expected: expect,
                stage: .sceneIRValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
        }

        // All stages passed
        return TestResult(
            folder: folder,
            expected: expect,
            stage: .success
        )
    }

    // MARK: - Detailed API

    /// Run smoke test on a single template and return detailed artifacts for Inspector UI
    public static func runSingleDetailed(
        folder: String,
        expect: String,
        loadFile: (String) throws -> Data
    ) -> DetailedResult {
        var template: Template?
        var sceneIR: SceneIR?
        var sceneIRJson: String?
        var compiledAnimations: [String: SceneIR] = [:]

        // Step 1: Load template.json
        let templatePath = "\(folder)/template.json"
        let templateData: Data
        do {
            templateData = try loadFile(templatePath)
        } catch {
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .decode,
                errorCategory: "FILE_ERROR",
                errorMessage: "Could not load \(templatePath): \(error.localizedDescription)"
            )
            return DetailedResult(testResult: testResult)
        }

        // Step 2: Decode Template
        do {
            template = try JSONDecoder().decode(Template.self, from: templateData)
        } catch {
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .decode,
                errorCategory: "DECODE_ERROR",
                errorMessage: "\(error)"
            )
            return DetailedResult(testResult: testResult, template: template)
        }

        guard let decodedTemplate = template else {
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .decode,
                errorCategory: "DECODE_ERROR",
                errorMessage: "Template is nil"
            )
            return DetailedResult(testResult: testResult)
        }

        // Step 3: Validate Template
        let templateValidation = TemplateValidator.validate(decodedTemplate)
        switch templateValidation {
        case .success:
            break
        case .failure(let error):
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .templateValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
            return DetailedResult(testResult: testResult, template: template)
        }

        // Get first scene
        guard let scene = decodedTemplate.scenes.first else {
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .templateValidate,
                errorCategory: "TEMPLATE_INVALID",
                errorMessage: "Template must have at least one scene"
            )
            return DetailedResult(testResult: testResult, template: template)
        }

        // Step 3.5 (PR#21-fixup): Load and validate all referenced images via ImageIO
        var loadedImages: [String: ImageInfo] = [:]
        if let images = scene.resources.images {
            for (imageId, filename) in images {
                let imagePath = "\(folder)/images/\(filename)"

                // Load image file
                let imageData: Data
                do {
                    imageData = try loadFile(imagePath)
                } catch {
                    let testResult = TestResult(
                        folder: folder,
                        expected: expect,
                        stage: .loadImage,
                        errorCategory: ImportError.resourceMissing(message: "").category,
                        errorMessage: "Image '\(imageId)' not found at \(imagePath)"
                    )
                    return DetailedResult(testResult: testResult, template: template, loadedImages: loadedImages)
                }

                // Validate image and extract dimensions
                // PR#26: Use shared validation from TemplateBundleLoader
                let validationResult = TemplateBundleLoader.validateAndExtractImageInfo(
                    data: imageData,
                    filename: filename,
                    imagePath: imagePath
                )
                switch validationResult {
                case .success(let imageInfo):
                    loadedImages[imageId] = imageInfo
                case .failure(let error):
                    let testResult = TestResult(
                        folder: folder,
                        expected: expect,
                        stage: .loadImage,
                        errorCategory: error.category,
                        errorMessage: error.message
                    )
                    return DetailedResult(testResult: testResult, template: template, loadedImages: loadedImages)
                }
            }
        }

        // Step 4: Load and compile all referenced Lottie animations
        for (animationId, filename) in scene.resources.animations {
            let animationPath = "\(folder)/animations/\(filename)"

            // Load Lottie file
            let lottieData: Data
            do {
                lottieData = try loadFile(animationPath)
            } catch {
                let testResult = TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .loadAnimation,
                    errorCategory: ImportError.animationMissing(message: "").category,
                    errorMessage: "Animation '\(animationId)' not found at \(animationPath)"
                )
                return DetailedResult(testResult: testResult, template: template, compiledAnimations: compiledAnimations, loadedImages: loadedImages)
            }

            // Decode Lottie
            let lottie: LottieAnimation
            do {
                lottie = try JSONDecoder().decode(LottieAnimation.self, from: lottieData)
            } catch {
                let testResult = TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .loadAnimation,
                    errorCategory: ImportError.animationInvalid(message: "").category,
                    errorMessage: "Animation '\(animationId)' decode failed: \(error)"
                )
                return DetailedResult(testResult: testResult, template: template, compiledAnimations: compiledAnimations, loadedImages: loadedImages)
            }

            // Validate Lottie
            let lottieValidation = LottieValidator.validate(lottie)
            switch lottieValidation {
            case .success:
                break
            case .failure(let error):
                let testResult = TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .lottieValidate,
                    errorCategory: error.category,
                    errorMessage: "Animation '\(animationId)': \(error.message)"
                )
                return DetailedResult(testResult: testResult, template: template, compiledAnimations: compiledAnimations, loadedImages: loadedImages)
            }

            // Compile Lottie → SceneIR
            let compileResult = LottieToSceneIRCompiler.compile(lottie)
            switch compileResult {
            case .success(let animSceneIR):
                compiledAnimations[animationId] = animSceneIR
            case .failure(let error):
                let testResult = TestResult(
                    folder: folder,
                    expected: expect,
                    stage: .lottieCompile,
                    errorCategory: error.category,
                    errorMessage: "Animation '\(animationId)': \(error.message)"
                )
                return DetailedResult(testResult: testResult, template: template, compiledAnimations: compiledAnimations, loadedImages: loadedImages)
            }
        }

        // Step 5: Compile Template → SceneIR with embedded animations and images
        // PR#20-fixup: Use Result API instead of throws
        // PR#21: Pass loadedImages to compiler
        let compileTemplateResult = TemplateToSceneIRCompiler.compile(
            template: decodedTemplate,
            compiledAnimations: compiledAnimations,
            loadedImages: loadedImages
        )
        let compiledSceneIR: SceneIR
        switch compileTemplateResult {
        case .success(let compiled):
            sceneIR = compiled
            compiledSceneIR = compiled
        case .failure(let error):
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .compile,
                errorCategory: error.category,
                errorMessage: error.message
            )
            return DetailedResult(testResult: testResult, template: template, compiledAnimations: compiledAnimations, loadedImages: loadedImages)
        }

        // Encode SceneIR to JSON
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let jsonData = try encoder.encode(compiledSceneIR)
            sceneIRJson = String(data: jsonData, encoding: .utf8)
        } catch {
            // Don't fail pipeline, just set sceneIRJson = nil
        }

        // Step 6: Validate SceneIR
        let sceneIRValidation = SceneIRValidator.validate(compiledSceneIR)
        switch sceneIRValidation {
        case .success:
            break
        case .failure(let error):
            let testResult = TestResult(
                folder: folder,
                expected: expect,
                stage: .sceneIRValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
            return DetailedResult(
                testResult: testResult,
                template: template,
                sceneIR: sceneIR,
                sceneIRJson: sceneIRJson,
                compiledAnimations: compiledAnimations,
                loadedImages: loadedImages
            )
        }

        // All stages passed
        let testResult = TestResult(
            folder: folder,
            expected: expect,
            stage: .success
        )

        return DetailedResult(
            testResult: testResult,
            template: template,
            sceneIR: sceneIR,
            sceneIRJson: sceneIRJson,
            compiledAnimations: compiledAnimations,
            loadedImages: loadedImages
        )
    }

    /// Run detailed tests on all folders in manifest
    public static func runAllDetailed(
        manifestData: Data,
        loadFile: (String) throws -> Data
    ) -> [DetailedResult] {
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            let testResult = TestResult(
                folder: "manifest.json",
                expected: "LOAD",
                stage: .decode,
                errorCategory: "MANIFEST_ERROR",
                errorMessage: "Could not decode manifest.json"
            )
            return [DetailedResult(testResult: testResult)]
        }

        return manifest.inputs.map { entry in
            runSingleDetailed(folder: entry.folder, expect: entry.expect, loadFile: loadFile)
        }
    }

    // PR#26: Image validation moved to TemplateBundleLoader.validateAndExtractImageInfo
    // SmokeRunner now uses shared implementation to avoid "two different truths"
}
