import Foundation

/// Animation Configuration - variant of animation for a scene.
/// Based on Template Structure Specification v1.0, Section 6.
public struct AnimationConfiguration: Codable, Equatable {
    public let id: String
    public let label: String?
    public let blocks: [BlockBinding]

    public init(id: String, label: String? = nil, blocks: [BlockBinding]) {
        self.id = id
        self.label = label
        self.blocks = blocks
    }
}

/// Binding between a block and an animation.
public struct BlockBinding: Codable, Equatable {
    public let blockId: String
    public let animationId: String

    public init(blockId: String, animationId: String) {
        self.blockId = blockId
        self.animationId = animationId
    }
}
