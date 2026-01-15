import XCTest
@testable import TVEToolCore
@testable import CoreTypes

final class CLIParserTests: XCTestCase {

    // MARK: - Success Cases

    func testParseOptions_ModeSelected_OK() throws {
        let options = try CLIParser.parseCompileOptions(["--mode", "selected"])

        XCTAssertEqual(options.mode, "selected")
        XCTAssertNil(options.sceneId)
    }

    func testParseOptions_SceneWithValue_OK() throws {
        let options = try CLIParser.parseCompileOptions(["--scene", "scene-1"])

        XCTAssertEqual(options.sceneId, "scene-1")
        XCTAssertNil(options.mode)
    }

    func testParseOptions_BothOptions_OK() throws {
        let options = try CLIParser.parseCompileOptions(["--scene", "scene-1", "--mode", "selected"])

        XCTAssertEqual(options.sceneId, "scene-1")
        XCTAssertEqual(options.mode, "selected")
    }

    func testParseOptions_EmptyArgs_OK() throws {
        let options = try CLIParser.parseCompileOptions([])

        XCTAssertNil(options.sceneId)
        XCTAssertNil(options.mode)
    }

    // MARK: - Error Cases

    func testParseOptions_SceneWithoutValue_ReturnsTemplateInvalid() {
        do {
            _ = try CLIParser.parseCompileOptions(["--scene"])
            XCTFail("Expected error for --scene without value")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("--scene requires a value"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testParseOptions_ModeWithoutValue_ReturnsTemplateInvalid() {
        do {
            _ = try CLIParser.parseCompileOptions(["--mode"])
            XCTFail("Expected error for --mode without value")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("--mode requires a value"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testParseOptions_UnknownOption_ReturnsTemplateInvalid() {
        do {
            _ = try CLIParser.parseCompileOptions(["--unknown"])
            XCTFail("Expected error for unknown option")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("unknown option"))
            XCTAssertTrue(error.message.contains("--unknown"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testParseOptions_ModeUnknown_ReturnsTemplateInvalid() {
        do {
            _ = try CLIParser.parseCompileOptions(["--mode", "invalid"])
            XCTFail("Expected error for unknown mode")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("unknown mode"))
            XCTAssertTrue(error.message.contains("invalid"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testParseOptions_ModeFull_ReturnsTemplateInvalid() {
        do {
            _ = try CLIParser.parseCompileOptions(["--mode", "full"])
            XCTFail("Expected error for mode 'full'")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("mode 'full' not supported"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    // MARK: - Edge Cases

    func testParseOptions_SceneFollowedByFlag_ReturnsTemplateInvalid() {
        // --scene --mode should fail (--mode is not a valid scene value)
        do {
            _ = try CLIParser.parseCompileOptions(["--scene", "--mode"])
            XCTFail("Expected error for --scene followed by flag")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("--scene requires a value"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testParseOptions_PositionalArgument_ReturnsTemplateInvalid() {
        // Positional argument without -- prefix should fail
        do {
            _ = try CLIParser.parseCompileOptions(["scene-1"])
            XCTFail("Expected error for positional argument")
        } catch let error as ImportError {
            XCTAssertEqual(error.category, "TEMPLATE_INVALID")
            XCTAssertTrue(error.message.contains("unknown option"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }
}
