import Foundation
import CoreTypes
import SceneIR

// MARK: - SmokeRunner

/// Runs Lottie files through the full TVEEngine pipeline and reports results.
/// Used by both tests and iOS DeviceSmokeApp.
public struct SmokeRunner {

    // MARK: - Types

    /// Stage where processing stopped
    public enum Stage: String, Codable {
        case decode = "decode"
        case lottieValidate = "lottie_validate"
        case compile = "compile"
        case sceneIRValidate = "sceneir_validate"
        case success = "success"
    }

    /// Result of running a single file through the pipeline
    public struct TestResult {
        public let file: String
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
            file: String,
            expected: String,
            stage: Stage,
            errorCategory: String? = nil,
            errorMessage: String? = nil
        ) {
            self.file = file
            self.expected = expected
            self.stage = stage
            self.errorCategory = errorCategory
            self.errorMessage = errorMessage
        }
    }

    // MARK: - Manifest

    public struct ManifestEntry: Codable {
        public let file: String
        public let expect: String
        public let note: String?

        public init(file: String, expect: String, note: String? = nil) {
            self.file = file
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

    /// Run smoke tests on all files listed in manifest
    /// - Parameters:
    ///   - manifestData: JSON data of manifest.json
    ///   - loadFile: Closure that loads file data by filename
    /// - Returns: Array of test results
    public static func runAll(
        manifestData: Data,
        loadFile: (String) throws -> Data
    ) -> [TestResult] {
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return [TestResult(
                file: "manifest.json",
                expected: "LOAD",
                stage: .decode,
                errorCategory: "MANIFEST_ERROR",
                errorMessage: "Could not decode manifest.json"
            )]
        }

        return manifest.inputs.map { entry in
            runSingle(file: entry.file, expect: entry.expect, loadFile: loadFile)
        }
    }

    /// Run smoke test on a single file through the full pipeline
    /// - Parameters:
    ///   - file: Filename
    ///   - expect: Expected result ("PASS" or "FAIL")
    ///   - loadFile: Closure that loads file data
    /// - Returns: Test result with stage and error info
    public static func runSingle(
        file: String,
        expect: String,
        loadFile: (String) throws -> Data
    ) -> TestResult {
        // Step 1: Load file
        let data: Data
        do {
            data = try loadFile(file)
        } catch {
            return TestResult(
                file: file,
                expected: expect,
                stage: .decode,
                errorCategory: "FILE_ERROR",
                errorMessage: "Could not load file: \(error.localizedDescription)"
            )
        }

        // Step 2: Decode Lottie
        let animation: LottieAnimation
        do {
            animation = try JSONDecoder().decode(LottieAnimation.self, from: data)
        } catch {
            return TestResult(
                file: file,
                expected: expect,
                stage: .decode,
                errorCategory: "DECODE_ERROR",
                errorMessage: "\(error)"
            )
        }

        // Step 3: Validate Lottie
        let lottieValidation = LottieValidator.validate(animation)
        switch lottieValidation {
        case .success:
            break
        case .failure(let error):
            return TestResult(
                file: file,
                expected: expect,
                stage: .lottieValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
        }

        // Step 4: Compile to SceneIR
        let compileResult = LottieToSceneIRCompiler.compile(animation)
        let sceneIR: SceneIR
        switch compileResult {
        case .success(let result):
            sceneIR = result
        case .failure(let error):
            return TestResult(
                file: file,
                expected: expect,
                stage: .compile,
                errorCategory: error.category,
                errorMessage: error.message
            )
        }

        // Step 5: Validate SceneIR
        let sceneIRValidation = SceneIRValidator.validate(sceneIR)
        switch sceneIRValidation {
        case .success:
            break
        case .failure(let error):
            return TestResult(
                file: file,
                expected: expect,
                stage: .sceneIRValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
        }

        // All stages passed
        return TestResult(
            file: file,
            expected: expect,
            stage: .success
        )
    }
}

