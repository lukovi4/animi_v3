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
public struct SceneResources: Codable, Equatable {
    /// Map of animationId -> filename (e.g., "media-2-3-0-p1" -> "media-2-3-0-p1.json")
    public let animations: [String: String]

    public init(animations: [String: String]) {
        self.animations = animations
    }
}
