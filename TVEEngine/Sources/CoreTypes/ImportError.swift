import Foundation

/// Error taxonomy for Template Import & Compile pipeline.
/// Based on Template Import & Compile Specification v1.0, Section 5.
public enum ImportError: Error, Equatable {
    /// Template structure is invalid (missing required fields, wrong types, unsupported schemaVersion).
    case templateInvalid(message: String)

    /// Fixed profile v1 violated: canvas must be 1080×1920 @ 30fps.
    case templateProfileUnsupported(message: String)

    /// Lottie animation file is missing.
    case animationMissing(message: String)

    /// Lottie animation structure is invalid (malformed JSON, missing required fields like layer.ind, non-integer fps).
    case animationInvalid(message: String)

    /// Lottie contains unsupported/forbidden feature.
    case lottieUnsupported(message: String)

    /// Binary resource (image/video) is missing.
    case resourceMissing(message: String)

    /// Resource has invalid format/color/alpha.
    case resourceInvalid(message: String)

    /// Lottie → SceneIR compilation failed.
    case compileFailed(message: String)

    /// Invalid binding: blockId ↔ animationId mismatch.
    case bindingInvalid(message: String)

    /// Category code for CLI output.
    public var category: String {
        switch self {
        case .templateInvalid:
            return "TEMPLATE_INVALID"
        case .templateProfileUnsupported:
            return "TEMPLATE_PROFILE_UNSUPPORTED"
        case .animationMissing:
            return "ANIMATION_MISSING"
        case .animationInvalid:
            return "ANIMATION_INVALID"
        case .lottieUnsupported:
            return "LOTTIE_UNSUPPORTED"
        case .resourceMissing:
            return "RESOURCE_MISSING"
        case .resourceInvalid:
            return "RESOURCE_INVALID"
        case .compileFailed:
            return "COMPILE_FAILED"
        case .bindingInvalid:
            return "BINDING_INVALID"
        }
    }

    /// Human-readable message.
    public var message: String {
        switch self {
        case .templateInvalid(let msg),
             .templateProfileUnsupported(let msg),
             .animationMissing(let msg),
             .animationInvalid(let msg),
             .lottieUnsupported(let msg),
             .resourceMissing(let msg),
             .resourceInvalid(let msg),
             .compileFailed(let msg),
             .bindingInvalid(let msg):
            return msg
        }
    }
}

extension ImportError: LocalizedError {
    public var errorDescription: String? {
        return "\(category): \(message)"
    }
}
