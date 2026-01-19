import Foundation

/// Scene within a Template.
/// Based on Template Structure Specification v1.0, Section 1.
public struct Scene: Codable, Equatable {
    public let sceneId: String
    public let durationFrames: Int
    public let background: BackgroundBlock
    public let mediaBlocks: [MediaBlock]
    public let animationConfigurations: [AnimationConfiguration]
    public let selectedAnimationConfiguration: String
    public let resources: SceneResources
    public let ui: UIMetadata?

    public init(
        sceneId: String,
        durationFrames: Int,
        background: BackgroundBlock,
        mediaBlocks: [MediaBlock],
        animationConfigurations: [AnimationConfiguration],
        selectedAnimationConfiguration: String,
        resources: SceneResources,
        ui: UIMetadata? = nil
    ) {
        self.sceneId = sceneId
        self.durationFrames = durationFrames
        self.background = background
        self.mediaBlocks = mediaBlocks
        self.animationConfigurations = animationConfigurations
        self.selectedAnimationConfiguration = selectedAnimationConfiguration
        self.resources = resources
        self.ui = ui
    }
}

/// Scene-local resources.
/// Based on Template Structure Specification v1.0, Section 8.
/// PR#21: Added images field for template bundle image resources.
public struct SceneResources: Codable, Equatable {
    /// Map of animationId -> filename (e.g., "media-2-3-0-p1" -> "media-2-3-0-p1.json")
    public let animations: [String: String]

    /// PR#21: Map of imageId -> filename (e.g., "photo1" -> "photo1.png")
    /// Images are loaded from <templateFolder>/images/<filename>
    public let images: [String: String]?

    public init(animations: [String: String], images: [String: String]? = nil) {
        self.animations = animations
        self.images = images
    }
}
