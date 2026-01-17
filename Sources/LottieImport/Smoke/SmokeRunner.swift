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

    /// Detailed result with pipeline artifacts for Inspector UI
    public struct DetailedResult {
        public let testResult: TestResult

        /// Decoded Lottie animation (nil if decode failed)
        public let lottie: LottieAnimation?

        /// Compiled SceneIR (nil if compile failed)
        public let sceneIR: SceneIR?

        /// Canonicalized SceneIR as pretty-printed JSON (nil if compile/encode failed)
        public let sceneIRJson: String?

        /// Error message if JSON encoding failed
        public let encodeErrorMessage: String?

        // MARK: - Node Tree Helpers

        /// Index of nodes by id for quick lookup
        public let nodeIndex: [String: SceneIRNode]

        /// Children grouped by parent id (nil key = root nodes)
        public let childrenByParent: [String?: [SceneIRNode]]

        /// Root nodes (nodes with no parent)
        public let rootNodes: [SceneIRNode]

        public init(
            testResult: TestResult,
            lottie: LottieAnimation? = nil,
            sceneIR: SceneIR? = nil,
            sceneIRJson: String? = nil,
            encodeErrorMessage: String? = nil,
            nodeIndex: [String: SceneIRNode] = [:],
            childrenByParent: [String?: [SceneIRNode]] = [:],
            rootNodes: [SceneIRNode] = []
        ) {
            self.testResult = testResult
            self.lottie = lottie
            self.sceneIR = sceneIR
            self.sceneIRJson = sceneIRJson
            self.encodeErrorMessage = encodeErrorMessage
            self.nodeIndex = nodeIndex
            self.childrenByParent = childrenByParent
            self.rootNodes = rootNodes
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

    // MARK: - Detailed API (PR#16)

    /// Run smoke test on a single file and return detailed artifacts for Inspector UI
    /// - Parameters:
    ///   - file: Filename
    ///   - expect: Expected result ("PASS" or "FAIL")
    ///   - loadFile: Closure that loads file data
    /// - Returns: Detailed result with TestResult + SceneIR + node tree helpers
    public static func runSingleDetailed(
        file: String,
        expect: String,
        loadFile: (String) throws -> Data
    ) -> DetailedResult {
        var lottie: LottieAnimation?
        var sceneIR: SceneIR?
        var sceneIRJson: String?
        var encodeErrorMessage: String?

        // Step 1: Load file
        let data: Data
        do {
            data = try loadFile(file)
        } catch {
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .decode,
                errorCategory: "FILE_ERROR",
                errorMessage: "Could not load file: \(error.localizedDescription)"
            )
            return DetailedResult(testResult: testResult)
        }

        // Step 2: Decode Lottie
        do {
            lottie = try JSONDecoder().decode(LottieAnimation.self, from: data)
        } catch {
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .decode,
                errorCategory: "DECODE_ERROR",
                errorMessage: "\(error)"
            )
            return DetailedResult(testResult: testResult, lottie: lottie)
        }

        guard let animation = lottie else {
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .decode,
                errorCategory: "DECODE_ERROR",
                errorMessage: "Lottie animation is nil"
            )
            return DetailedResult(testResult: testResult)
        }

        // Step 3: Validate Lottie
        let lottieValidation = LottieValidator.validate(animation)
        switch lottieValidation {
        case .success:
            break
        case .failure(let error):
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .lottieValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
            return DetailedResult(testResult: testResult, lottie: lottie)
        }

        // Step 4: Compile to SceneIR
        let compileResult = LottieToSceneIRCompiler.compile(animation)
        switch compileResult {
        case .success(let result):
            sceneIR = result
        case .failure(let error):
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .compile,
                errorCategory: error.category,
                errorMessage: error.message
            )
            return DetailedResult(testResult: testResult, lottie: lottie)
        }

        guard let compiledSceneIR = sceneIR else {
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .compile,
                errorCategory: "COMPILE_ERROR",
                errorMessage: "SceneIR is nil"
            )
            return DetailedResult(testResult: testResult, lottie: lottie)
        }

        // Step 4.5: Encode SceneIR to JSON
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let jsonData = try encoder.encode(compiledSceneIR)
            sceneIRJson = String(data: jsonData, encoding: .utf8)
        } catch {
            encodeErrorMessage = "JSON encode failed: \(error)"
            // Don't fail pipeline, just set sceneIRJson = nil
        }

        // Step 5: Validate SceneIR
        let sceneIRValidation = SceneIRValidator.validate(compiledSceneIR)
        switch sceneIRValidation {
        case .success:
            break
        case .failure(let error):
            let testResult = TestResult(
                file: file,
                expected: expect,
                stage: .sceneIRValidate,
                errorCategory: error.category,
                errorMessage: error.message
            )
            // Build node tree even if validation failed (for debugging)
            let (nodeIndex, childrenByParent, rootNodes) = buildNodeTree(compiledSceneIR)
            return DetailedResult(
                testResult: testResult,
                lottie: lottie,
                sceneIR: sceneIR,
                sceneIRJson: sceneIRJson,
                encodeErrorMessage: encodeErrorMessage,
                nodeIndex: nodeIndex,
                childrenByParent: childrenByParent,
                rootNodes: rootNodes
            )
        }

        // All stages passed - build node tree
        let (nodeIndex, childrenByParent, rootNodes) = buildNodeTree(compiledSceneIR)

        let testResult = TestResult(
            file: file,
            expected: expect,
            stage: .success
        )

        return DetailedResult(
            testResult: testResult,
            lottie: lottie,
            sceneIR: sceneIR,
            sceneIRJson: sceneIRJson,
            encodeErrorMessage: encodeErrorMessage,
            nodeIndex: nodeIndex,
            childrenByParent: childrenByParent,
            rootNodes: rootNodes
        )
    }

    /// Run detailed tests on all files in manifest
    public static func runAllDetailed(
        manifestData: Data,
        loadFile: (String) throws -> Data
    ) -> [DetailedResult] {
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            let testResult = TestResult(
                file: "manifest.json",
                expected: "LOAD",
                stage: .decode,
                errorCategory: "MANIFEST_ERROR",
                errorMessage: "Could not decode manifest.json"
            )
            return [DetailedResult(testResult: testResult)]
        }

        return manifest.inputs.map { entry in
            runSingleDetailed(file: entry.file, expect: entry.expect, loadFile: loadFile)
        }
    }

    // MARK: - Node Tree Builder

    /// Build node tree helpers from SceneIR
    /// - Returns: (nodeIndex, childrenByParent, rootNodes)
    private static func buildNodeTree(_ sceneIR: SceneIR) -> (
        nodeIndex: [String: SceneIRNode],
        childrenByParent: [String?: [SceneIRNode]],
        rootNodes: [SceneIRNode]
    ) {
        // Build node index
        var nodeIndex: [String: SceneIRNode] = [:]
        for node in sceneIR.nodes {
            nodeIndex[node.id] = node
        }

        // Build renderOrder position map for sorting
        var renderOrderPosition: [String: Int] = [:]
        for (index, id) in sceneIR.renderOrder.enumerated() {
            renderOrderPosition[id] = index
        }

        // Group children by parent
        var childrenByParent: [String?: [SceneIRNode]] = [:]
        for node in sceneIR.nodes {
            let parentKey = node.parent
            if childrenByParent[parentKey] == nil {
                childrenByParent[parentKey] = []
            }
            childrenByParent[parentKey]?.append(node)
        }

        // Sort children: by renderOrder position, then by id
        for (key, children) in childrenByParent {
            childrenByParent[key] = children.sorted { a, b in
                let posA = renderOrderPosition[a.id] ?? Int.max
                let posB = renderOrderPosition[b.id] ?? Int.max
                if posA != posB {
                    return posA < posB
                }
                return a.id < b.id
            }
        }

        // Root nodes (parent == nil)
        let rootNodes = childrenByParent[nil] ?? []

        return (nodeIndex, childrenByParent, rootNodes)
    }
}

