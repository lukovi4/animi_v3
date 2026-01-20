import Testing
import Foundation
@testable import Importer
@testable import SceneIR
@testable import CoreTypes

struct TemplateBundleImporterTests {

    // MARK: - Fixture Path Helper

    private func fixtureBundleURL(_ name: String) throws -> URL {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: nil, subdirectory: "Fixtures") else {
            throw NSError(domain: "TestError", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Fixture bundle not found: \(name)"
            ])
        }
        return url
    }

    // MARK: - PR#26: Success Tests

    @Test("compile-template-bundle succeeds with valid bundle")
    func testCompileTemplateBundle_Succeeds() throws {
        let bundleURL = try fixtureBundleURL("template_bundle_minimal")

        let sceneIR = try TemplateBundleImporter.compileSceneIR(bundleURL: bundleURL)

        // Verify canvas from template.json
        #expect(sceneIR.canvas.width == 1080)
        #expect(sceneIR.canvas.height == 1920)
        #expect(sceneIR.canvas.fps == 30)
        #expect(sceneIR.canvas.frameCount == 90)

        // Verify root node exists
        let rootNode = sceneIR.nodes.first { $0.id == "root" }
        #expect(rootNode != nil, "root node should exist")
        #expect(rootNode?.ty == .group)

        // Verify mediaBlock node exists
        let mbNode = sceneIR.nodes.first { $0.id == "mb_block-1" }
        #expect(mbNode != nil, "mb_block-1 should exist")

        // Verify precomp node exists (animation was compiled)
        let pcNode = sceneIR.nodes.first { $0.id == "pc_block-1" }
        #expect(pcNode != nil, "pc_block-1 should exist (animation compiled)")

        // Verify precomp payload ref
        if case .precomp(let payload) = pcNode?.payload {
            #expect(payload.ref == "anim_anim-1", "precomp ref should match animId")
        } else {
            Issue.record("pc_block-1 should have precomp payload")
        }

        // Verify resources.precomps contains compiled animation
        #expect(sceneIR.resources?.precomps != nil)
        #expect(sceneIR.resources?.precomps?["anim_anim-1"] != nil, "precomp should be in resources")
    }

    // MARK: - PR#26: Missing Animation File Tests

    @Test("compile-template-bundle fails with missing animation file")
    func testCompileTemplateBundle_MissingAnimationFile_Fails() throws {
        // Create a temporary bundle with missing animation
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_bundle_missing_anim_\(UUID().uuidString)")

        // Create bundle structure
        try FileManager.default.createDirectory(
            at: tempDir.appendingPathComponent("animations"),
            withIntermediateDirectories: true
        )

        // Write template.json that references non-existent animation
        let templateJSON = """
        {
          "schemaVersion": "1.0",
          "templateId": "test-missing-anim",
          "canvas": { "width": 1080, "height": 1920, "fps": 30 },
          "scenes": [{
            "sceneId": "scene-1",
            "durationFrames": 90,
            "background": {
              "id": "bg",
              "z": 0,
              "default": { "type": "color", "color": [1,1,1,1] },
              "content": { "allowed": ["color"], "fit": "cover" },
              "audio": { "enabled": false }
            },
            "mediaBlocks": [{
              "id": "block-1",
              "z": 10,
              "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
              "content": { "allowed": ["photo"], "fit": "cover" }
            }],
            "animationConfigurations": [{
              "id": "default",
              "label": "Default",
              "blocks": [{ "blockId": "block-1", "animationId": "missing-anim" }]
            }],
            "selectedAnimationConfiguration": "default",
            "resources": {
              "animations": { "missing-anim": "does-not-exist.json" }
            }
          }]
        }
        """

        try templateJSON.write(
            to: tempDir.appendingPathComponent("template.json"),
            atomically: true,
            encoding: .utf8
        )

        // Should fail with ANIMATION_MISSING
        do {
            _ = try TemplateBundleImporter.compileSceneIR(bundleURL: tempDir)
            Issue.record("Should have thrown error for missing animation")
        } catch let error as ImportError {
            #expect(error.category == "ANIMATION_MISSING", "Error category should be ANIMATION_MISSING, got: \(error.category)")
            #expect(error.message.contains("missing-anim"), "Error should mention animationId")
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }

        // Cleanup
        try? FileManager.default.removeItem(at: tempDir)
    }

    // MARK: - PR#26: Missing template.json Tests

    @Test("compile-template-bundle fails with missing template.json")
    func testCompileTemplateBundle_MissingTemplateJSON_Fails() throws {
        // Create empty temporary directory
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_bundle_no_template_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Should fail with TEMPLATE_INVALID
        do {
            _ = try TemplateBundleImporter.compileSceneIR(bundleURL: tempDir)
            Issue.record("Should have thrown error for missing template.json")
        } catch let error as ImportError {
            #expect(error.category == "TEMPLATE_INVALID", "Error category should be TEMPLATE_INVALID")
            #expect(error.message.contains("template.json"), "Error should mention template.json")
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }

        // Cleanup
        try? FileManager.default.removeItem(at: tempDir)
    }

    // MARK: - PR#26: Loader Shared Functions Tests

    @Test("TemplateBundleLoader.loadTemplate returns correct template")
    func testLoaderLoadTemplate() throws {
        let bundleURL = try fixtureBundleURL("template_bundle_minimal")

        let result = TemplateBundleLoader.loadTemplate(bundleURL: bundleURL)

        guard case .success(let template) = result else {
            Issue.record("loadTemplate should succeed")
            return
        }

        #expect(template.templateId == "test-bundle-minimal")
        #expect(template.canvas.width == 1080)
        #expect(template.scenes.count == 1)
        #expect(template.scenes[0].sceneId == "scene-1")
    }

    @Test("TemplateBundleLoader.resolveResources loads animations")
    func testLoaderResolveResources() throws {
        let bundleURL = try fixtureBundleURL("template_bundle_minimal")

        // First load template
        guard case .success(let template) = TemplateBundleLoader.loadTemplate(bundleURL: bundleURL) else {
            Issue.record("loadTemplate should succeed")
            return
        }

        let scene = template.scenes[0]

        // Resolve resources
        let result = TemplateBundleLoader.resolveResources(scene: scene, bundleURL: bundleURL)

        guard case .success(let resources) = result else {
            if case .failure(let error) = result {
                Issue.record("resolveResources failed: \(error.category): \(error.message)")
            }
            return
        }

        // Animation should be compiled
        #expect(resources.animations.count == 1)
        #expect(resources.animations["anim-1"] != nil, "anim-1 should be in compiled animations")

        // No images in this fixture
        #expect(resources.images.isEmpty)
    }

    // MARK: - PR#27: Path Validation Unit Tests

    @Test("validateRelativePath allows valid relative paths")
    func testValidateRelativePath_ValidPaths() {
        // Simple filename
        #expect(TemplateBundleLoader.validateRelativePath("anim.json", resourceType: "Animation", resourceId: "a1") == nil)

        // Relative path with subdirectory
        #expect(TemplateBundleLoader.validateRelativePath("animations/anim.json", resourceType: "Animation", resourceId: "a1") == nil)

        // Filename with dots (not traversal) - PR#27 fix
        #expect(TemplateBundleLoader.validateRelativePath("a..b.json", resourceType: "Animation", resourceId: "a1") == nil)

        // Filename with multiple dots
        #expect(TemplateBundleLoader.validateRelativePath("file.name.with.dots.json", resourceType: "Animation", resourceId: "a1") == nil)

        // Deep path
        #expect(TemplateBundleLoader.validateRelativePath("a/b/c/file.json", resourceType: "Animation", resourceId: "a1") == nil)
    }

    @Test("validateRelativePath rejects path traversal (..)")
    func testValidateRelativePath_RejectsTraversal() {
        // Leading traversal
        let err1 = TemplateBundleLoader.validateRelativePath("../anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains("traversal") == true)

        // Mid-path traversal
        let err2 = TemplateBundleLoader.validateRelativePath("animations/../anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err2 != nil)
        #expect(err2?.message.contains("traversal") == true)

        // Trailing traversal
        let err3 = TemplateBundleLoader.validateRelativePath("animations/..", resourceType: "Animation", resourceId: "a1")
        #expect(err3 != nil)
        #expect(err3?.message.contains("traversal") == true)
    }

    @Test("validateRelativePath rejects dot component (.)")
    func testValidateRelativePath_RejectsDotComponent() {
        // Single dot as component
        let err1 = TemplateBundleLoader.validateRelativePath("./anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains(".") == true)

        // Mid-path dot
        let err2 = TemplateBundleLoader.validateRelativePath("animations/./anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err2 != nil)
    }

    @Test("validateRelativePath rejects absolute paths")
    func testValidateRelativePath_RejectsAbsolutePaths() {
        // Unix absolute
        let err1 = TemplateBundleLoader.validateRelativePath("/etc/passwd", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains("relative") == true)

        // Home directory
        let err2 = TemplateBundleLoader.validateRelativePath("~/.config/file", resourceType: "Animation", resourceId: "a1")
        #expect(err2 != nil)
        #expect(err2?.message.contains("relative") == true)
    }

    @Test("validateRelativePath rejects Windows drive letters")
    func testValidateRelativePath_RejectsWindowsDriveLetter() {
        // C: drive
        let err1 = TemplateBundleLoader.validateRelativePath("C:anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains("Windows drive letter") == true)

        // D: drive with backslash
        let err2 = TemplateBundleLoader.validateRelativePath("D:\\folder\\file.json", resourceType: "Animation", resourceId: "a1")
        #expect(err2 != nil) // Will fail on backslash first
    }

    @Test("validateRelativePath rejects backslash")
    func testValidateRelativePath_RejectsBackslash() {
        // Windows-style path
        let err1 = TemplateBundleLoader.validateRelativePath("animations\\anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains("backslash") == true)
    }

    @Test("validateRelativePath rejects empty path")
    func testValidateRelativePath_RejectsEmptyPath() {
        let err = TemplateBundleLoader.validateRelativePath("", resourceType: "Animation", resourceId: "a1")
        #expect(err != nil)
        #expect(err?.message.contains("empty") == true)
    }

    // MARK: - PR#28: Path Validation Polish Tests

    @Test("validateRelativePath rejects double slash (empty component)")
    func testValidateRelativePath_RejectsDoubleSlash() {
        // a//b.json - double slash = empty component
        let err1 = TemplateBundleLoader.validateRelativePath("a//b.json", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains("empty component") == true || err1?.message.contains("double slash") == true)

        // a/b//c.json - nested double slash
        let err2 = TemplateBundleLoader.validateRelativePath("a/b//c.json", resourceType: "Animation", resourceId: "a1")
        #expect(err2 != nil)
        #expect(err2?.message.contains("empty component") == true || err2?.message.contains("double slash") == true)

        // animations//anim.json
        let err3 = TemplateBundleLoader.validateRelativePath("animations//anim.json", resourceType: "Animation", resourceId: "a1")
        #expect(err3 != nil)
    }

    @Test("validateRelativePath rejects trailing slash")
    func testValidateRelativePath_RejectsTrailingSlash() {
        // animations/ - trailing slash indicates directory
        let err1 = TemplateBundleLoader.validateRelativePath("animations/", resourceType: "Animation", resourceId: "a1")
        #expect(err1 != nil)
        #expect(err1?.message.contains("trailing slash") == true)

        // a/b/c/ - nested trailing slash
        let err2 = TemplateBundleLoader.validateRelativePath("a/b/c/", resourceType: "Animation", resourceId: "a1")
        #expect(err2 != nil)
        #expect(err2?.message.contains("trailing slash") == true)
    }

    @Test("validateRelativePath allows valid paths without double slash or trailing slash")
    func testValidateRelativePath_AllowsValidPaths() {
        // Normal paths should still work
        #expect(TemplateBundleLoader.validateRelativePath("anim.json", resourceType: "Animation", resourceId: "a1") == nil)
        #expect(TemplateBundleLoader.validateRelativePath("animations/anim.json", resourceType: "Animation", resourceId: "a1") == nil)
        #expect(TemplateBundleLoader.validateRelativePath("a/b/c/file.json", resourceType: "Animation", resourceId: "a1") == nil)
    }

    // MARK: - PR#26-fixup2: Path Validation Integration Tests

    @Test("compile-template-bundle fails when animation path contains traversal (..)")
    func testCompileTemplateBundle_AnimationPathTraversal_Fails() throws {
        // Create a temporary bundle with path traversal
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_bundle_traversal_\(UUID().uuidString)")

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Write template.json with path traversal (..)
        let templateJSON = """
        {
          "schemaVersion": "1.0",
          "templateId": "test-traversal-path",
          "canvas": { "width": 1080, "height": 1920, "fps": 30 },
          "scenes": [{
            "sceneId": "scene-1",
            "durationFrames": 90,
            "background": {
              "id": "bg",
              "z": 0,
              "default": { "type": "color", "color": [1,1,1,1] },
              "content": { "allowed": ["color"], "fit": "cover" },
              "audio": { "enabled": false }
            },
            "mediaBlocks": [{
              "id": "block-1",
              "z": 10,
              "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
              "content": { "allowed": ["photo"], "fit": "cover" }
            }],
            "animationConfigurations": [{
              "id": "default",
              "label": "Default",
              "blocks": [{ "blockId": "block-1", "animationId": "anim-1" }]
            }],
            "selectedAnimationConfiguration": "default",
            "resources": {
              "animations": { "anim-1": "../escape/anim-1.json" }
            }
          }]
        }
        """

        try templateJSON.write(
            to: tempDir.appendingPathComponent("template.json"),
            atomically: true,
            encoding: .utf8
        )

        // Should fail with TEMPLATE_INVALID (path contains ..)
        do {
            _ = try TemplateBundleImporter.compileSceneIR(bundleURL: tempDir)
            Issue.record("Should have thrown error for path traversal")
        } catch let error as ImportError {
            #expect(error.category == "TEMPLATE_INVALID", "Error category should be TEMPLATE_INVALID, got: \(error.category)")
            #expect(error.message.contains(".."), "Error should mention '..'")
            #expect(error.message.contains("traversal"), "Error should mention 'traversal'")
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }

        // Cleanup
        try? FileManager.default.removeItem(at: tempDir)
    }

    @Test("compile-template-bundle fails when animation path is absolute")
    func testCompileTemplateBundle_AnimationAbsolutePath_Fails() throws {
        // Create a temporary bundle with absolute path
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_bundle_absolute_\(UUID().uuidString)")

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Write template.json with absolute path
        let templateJSON = """
        {
          "schemaVersion": "1.0",
          "templateId": "test-absolute-path",
          "canvas": { "width": 1080, "height": 1920, "fps": 30 },
          "scenes": [{
            "sceneId": "scene-1",
            "durationFrames": 90,
            "background": {
              "id": "bg",
              "z": 0,
              "default": { "type": "color", "color": [1,1,1,1] },
              "content": { "allowed": ["color"], "fit": "cover" },
              "audio": { "enabled": false }
            },
            "mediaBlocks": [{
              "id": "block-1",
              "z": 10,
              "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
              "content": { "allowed": ["photo"], "fit": "cover" }
            }],
            "animationConfigurations": [{
              "id": "default",
              "label": "Default",
              "blocks": [{ "blockId": "block-1", "animationId": "anim-1" }]
            }],
            "selectedAnimationConfiguration": "default",
            "resources": {
              "animations": { "anim-1": "/etc/passwd" }
            }
          }]
        }
        """

        try templateJSON.write(
            to: tempDir.appendingPathComponent("template.json"),
            atomically: true,
            encoding: .utf8
        )

        // Should fail with TEMPLATE_INVALID (absolute path)
        do {
            _ = try TemplateBundleImporter.compileSceneIR(bundleURL: tempDir)
            Issue.record("Should have thrown error for absolute path")
        } catch let error as ImportError {
            #expect(error.category == "TEMPLATE_INVALID", "Error category should be TEMPLATE_INVALID, got: \(error.category)")
            #expect(error.message.contains("relative"), "Error should mention 'relative'")
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }

        // Cleanup
        try? FileManager.default.removeItem(at: tempDir)
    }
}
