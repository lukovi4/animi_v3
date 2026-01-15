import Foundation

/// Background block - special media block that always exists.
/// Based on Template Structure Specification v1.0, Section 4.
public struct BackgroundBlock: Codable, Equatable {
    public let id: String
    public let z: Int
    public let `default`: BackgroundDefault
    public let content: ContentSpec
    public let audio: AudioSpec?
    public let ui: BlockUIMetadata?

    public init(
        id: String,
        z: Int,
        default: BackgroundDefault,
        content: ContentSpec,
        audio: AudioSpec? = nil,
        ui: BlockUIMetadata? = nil
    ) {
        self.id = id
        self.z = z
        self.default = `default`
        self.content = content
        self.audio = audio
        self.ui = ui
    }
}

/// Default content for background.
public struct BackgroundDefault: Codable, Equatable {
    public let type: ContentType
    public let color: [Float]?

    public init(type: ContentType, color: [Float]? = nil) {
        self.type = type
        self.color = color
    }
}

/// Content type for media blocks.
public enum ContentType: String, Codable, Equatable {
    case color
    case photo
    case video
}

/// Content specification for a block.
public struct ContentSpec: Codable, Equatable {
    public let allowed: [ContentType]
    public let fit: FitMode

    public init(allowed: [ContentType], fit: FitMode) {
        self.allowed = allowed
        self.fit = fit
    }
}

/// Fit mode for content within a slot.
public enum FitMode: String, Codable, Equatable {
    case cover
    case contain
}

/// Audio specification for a block.
public struct AudioSpec: Codable, Equatable {
    public let enabled: Bool

    public init(enabled: Bool) {
        self.enabled = enabled
    }
}

/// UI metadata for a block.
public struct BlockUIMetadata: Codable, Equatable {
    public let editMode: EditMode?
    public let editFrame: Int?

    public init(editMode: EditMode? = nil, editFrame: Int? = nil) {
        self.editMode = editMode
        self.editFrame = editFrame
    }
}

/// Edit mode for editor UI.
public enum EditMode: String, Codable, Equatable {
    case freezeAtFrame
}
