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
        // PR#20-fixup2: durationFrames must be >= 1
        let template = try parseTemplate("invalid_zero_duration")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for zero durationFrames")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("durationFrames must be >= 1"))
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

    // MARK: - PR#25: cornerRadius Validation

    func testNegativeCornerRadius() throws {
        let template = try parseTemplate("invalid_negative_corner_radius")
        let result = TemplateValidator.validate(template)

        switch result {
        case .success:
            XCTFail("Expected TEMPLATE_INVALID error for negative cornerRadius")
        case .failure(let error):
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("cornerRadius must be >= 0"))
        }
    }
}
