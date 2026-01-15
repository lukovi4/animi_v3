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
