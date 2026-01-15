import Foundation

// MARK: - SceneIR Stub (PR#1)
// Based on SceneIR Specification v1.0
// Full implementation will be done in Этап 2.

/// SceneIR container (stub).
public struct SceneIR: Codable, Equatable {
    public let version: Int
    public let requires: [String]
    public let canvas: SceneIRCanvas
    public let nodes: [SceneIRNode]
    public let renderOrder: [String]
    public let resources: SceneIRResources

    public init(
        version: Int = 1,
        requires: [String] = ["core.v1"],
        canvas: SceneIRCanvas,
        nodes: [SceneIRNode] = [],
        renderOrder: [String] = [],
        resources: SceneIRResources = SceneIRResources()
    ) {
        self.version = version
        self.requires = requires
        self.canvas = canvas
        self.nodes = nodes
        self.renderOrder = renderOrder
        self.resources = resources
    }
}

/// SceneIR canvas definition.
public struct SceneIRCanvas: Codable, Equatable {
    public let width: Int
    public let height: Int
    public let fps: Int
    public let frameCount: Int

    public init(width: Int, height: Int, fps: Int, frameCount: Int) {
        self.width = width
        self.height = height
        self.fps = fps
        self.frameCount = frameCount
    }
}

/// SceneIR node (stub).
public struct SceneIRNode: Codable, Equatable {
    public let id: String
    public let ty: String

    public init(id: String, ty: String) {
        self.id = id
        self.ty = ty
    }
}

/// SceneIR resources (stub).
public struct SceneIRResources: Codable, Equatable {
    public let images: [String: ImageResource]?
    public let precomps: [String: PrecompResource]?

    public init(
        images: [String: ImageResource]? = nil,
        precomps: [String: PrecompResource]? = nil
    ) {
        self.images = images
        self.precomps = precomps
    }
}

/// Image resource (stub).
public struct ImageResource: Codable, Equatable {
    public let w: Int
    public let h: Int
    public let uri: String
    public let cs: String
    public let alpha: String

    public init(w: Int, h: Int, uri: String, cs: String = "srgb", alpha: String = "straight") {
        self.w = w
        self.h = h
        self.uri = uri
        self.cs = cs
        self.alpha = alpha
    }
}

/// Precomp resource (stub).
public struct PrecompResource: Codable, Equatable {
    public let sceneIR: SceneIR

    public init(sceneIR: SceneIR) {
        self.sceneIR = sceneIR
    }
}
