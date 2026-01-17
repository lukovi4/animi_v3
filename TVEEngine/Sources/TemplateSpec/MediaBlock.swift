import Foundation

/// MediaBlock - content slot for user content.
/// Based on Template Structure Specification v1.0, Section 5.
public struct MediaBlock: Codable, Equatable {
    public let id: String
    public let z: Int
    public let opacity: Float?
    public let transform: Transform?
    public let slotRect: SlotRect
    public let mask: MaskSpec?
    public let cornerRadius: Float?
    public let content: ContentSpec
    public let audio: AudioSpec?
    public let ui: BlockUIMetadata?

    public init(
        id: String,
        z: Int,
        opacity: Float? = nil,
        transform: Transform? = nil,
        slotRect: SlotRect,
        mask: MaskSpec? = nil,
        cornerRadius: Float? = nil,
        content: ContentSpec,
        audio: AudioSpec? = nil,
        ui: BlockUIMetadata? = nil
    ) {
        self.id = id
        self.z = z
        self.opacity = opacity
        self.transform = transform
        self.slotRect = slotRect
        self.mask = mask
        self.cornerRadius = cornerRadius
        self.content = content
        self.audio = audio
        self.ui = ui
    }

    /// Effective opacity (default = 1).
    public var effectiveOpacity: Float {
        opacity ?? 1.0
    }

    /// Effective corner radius (default = 0).
    public var effectiveCornerRadius: Float {
        cornerRadius ?? 0.0
    }
}

/// Transform for a media block.
public struct Transform: Codable, Equatable {
    public let pos: [Float]
    public let scale: [Float]
    public let rotDeg: Float
    public let anchor: [Float]

    public init(
        pos: [Float] = [0, 0],
        scale: [Float] = [1, 1],
        rotDeg: Float = 0,
        anchor: [Float] = [0.5, 0.5]
    ) {
        self.pos = pos
        self.scale = scale
        self.rotDeg = rotDeg
        self.anchor = anchor
    }

    /// Identity transform (default).
    public static let identity = Transform()
}

/// Slot rectangle in Canvas Space.
public struct SlotRect: Codable, Equatable {
    public let x: Float
    public let y: Float
    public let w: Float
    public let h: Float

    public init(x: Float, y: Float, w: Float, h: Float) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }
}

/// Mask specification for a slot.
public struct MaskSpec: Codable, Equatable {
    public let type: MaskType
    public let invert: Bool

    public init(type: MaskType, invert: Bool = false) {
        self.type = type
        self.invert = invert
    }
}

/// Mask type.
public enum MaskType: String, Codable, Equatable {
    case circle
    case rect
    case path
}
