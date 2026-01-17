import Foundation
import CoreTypes

/// Validator for Lottie animations.
/// Based on Lottie Import Specification v1.0.
///
/// ## Error Categories Contract (PR#10.1 D1)
///
/// | Stage | Category | Usage |
/// |-------|----------|-------|
/// | Decode Lottie JSON (Codable) | `ANIMATION_INVALID` | Failed to parse lottie: ... |
/// | LottieValidator | `ANIMATION_INVALID` | Malformed JSON, missing required fields (layer.ind), non-integer fps |
/// | LottieValidator | `LOTTIE_UNSUPPORTED` | Forbidden features (markers, blend modes, skew, expressions, stroke/gradient) |
/// | LottieValidator | `RESOURCE_INVALID` | Asset format issues (premultiplied alpha, unsupported formats) |
/// | LottieToSceneIRCompiler | Same categories as above | Compilation errors |
/// | SceneIRValidator | `TEMPLATE_INVALID` | Invalid SceneIR structure |
///
public enum LottieValidator {

    // MARK: - Public API

    /// Validates a Lottie animation for supported features.
    /// - Parameter animation: The Lottie animation to validate.
    /// - Returns: `.success(())` if valid, `.failure(ImportError)` otherwise.
    public static func validate(_ animation: LottieAnimation) -> Result<Void, ImportError> {
        // 1. Validate fps is integer (PR#10 critical correction #1)
        if let error = validateFPS(animation.fr) {
            return .failure(error)
        }

        // 2. Validate no markers (FORBIDDEN)
        if let error = validateNoMarkers(animation) {
            return .failure(error)
        }

        // 3. Validate layers
        if let error = validateLayers(animation.layers, animation: animation) {
            return .failure(error)
        }

        // 4. Validate assets
        if let error = validateAssets(animation.assets) {
            return .failure(error)
        }

        return .success(())
    }

    // MARK: - FPS Validation

    /// Validates that fps is a whole number (PR#10 critical correction #1).
    private static func validateFPS(_ fps: Float) -> ImportError? {
        let isWholeNumber = fps == Float(Int(fps))
        guard isWholeNumber else {
            return .animationInvalid(
                message: "lottie: fps must be integer, got \(fps)"
            )
        }
        return nil
    }

    // MARK: - Markers Validation

    private static func validateNoMarkers(_ animation: LottieAnimation) -> ImportError? {
        if let markers = animation.markers, !markers.isEmpty {
            return .lottieUnsupported(
                message: "lottie: markers are forbidden"
            )
        }
        return nil
    }

    // MARK: - Layers Validation

    private static func validateLayers(_ layers: [LottieLayer], animation: LottieAnimation) -> ImportError? {
        var seenIndices = Set<Int>()

        for layer in layers {
            // Validate layer.ind is present (PR#10 critical correction #4)
            guard let ind = layer.ind else {
                return .animationInvalid(
                    message: "lottie: layer.ind is required, layer '\(layer.nm ?? "unnamed")' has no ind"
                )
            }

            // Check for duplicate indices
            if seenIndices.contains(ind) {
                return .animationInvalid(
                    message: "lottie: duplicate layer index \(ind)"
                )
            }
            seenIndices.insert(ind)

            // Validate layer type
            if let error = validateLayerType(layer) {
                return error
            }

            // Validate blend mode (bm != 0 → FORBIDDEN)
            if let error = validateBlendMode(layer) {
                return error
            }

            // Validate time stretch (FORBIDDEN)
            if let error = validateTimeStretch(layer) {
                return error
            }

            // Validate transform (no skew)
            if let error = validateTransform(layer.ks, layerName: layer.nm ?? "layer_\(ind)") {
                return error
            }

            // Validate masks
            if let error = validateMasks(layer.masksProperties, layerName: layer.nm ?? "layer_\(ind)") {
                return error
            }

            // Validate shapes (for shape layers)
            if layer.ty == .shape {
                if let error = validateShapes(layer.shapes, layerName: layer.nm ?? "layer_\(ind)") {
                    return error
                }
            }

            // Validate parent reference exists
            if let parent = layer.parent {
                guard seenIndices.contains(parent) || layers.contains(where: { $0.ind == parent }) else {
                    return .animationInvalid(
                        message: "lottie: layer '\(layer.nm ?? "unnamed")' references non-existent parent \(parent)"
                    )
                }
            }

            // Validate track matte
            if let error = validateTrackMatte(layer, allLayers: layers) {
                return error
            }
        }

        return nil
    }

    // MARK: - Layer Type Validation

    private static func validateLayerType(_ layer: LottieLayer) -> ImportError? {
        switch layer.ty {
        case .precomp, .image, .null, .shape:
            // Supported layer types
            return nil
        case .solid, .text, .audio, .video, .videoPlaceholder, .imagePlaceholder,
             .imageSequence, .guide, .adjustment, .camera, .light, .data:
            return .lottieUnsupported(
                message: "lottie: layer type \(layer.ty.rawValue) is not supported"
            )
        }
    }

    // MARK: - Blend Mode Validation

    private static func validateBlendMode(_ layer: LottieLayer) -> ImportError? {
        if let bm = layer.bm, bm != 0 {
            return .lottieUnsupported(
                message: "lottie: blend mode \(bm) is forbidden (only normal=0 allowed)"
            )
        }
        return nil
    }

    // MARK: - Time Stretch Validation

    private static func validateTimeStretch(_ layer: LottieLayer) -> ImportError? {
        if let sr = layer.sr, sr != 1.0 {
            return .lottieUnsupported(
                message: "lottie: time stretch is forbidden"
            )
        }
        return nil
    }

    // MARK: - Transform Validation

    private static func validateTransform(_ transform: LottieTransform?, layerName: String) -> ImportError? {
        guard let tr = transform else { return nil }

        // Skew is forbidden
        if tr.sk != nil || tr.sa != nil {
            return .lottieUnsupported(
                message: "lottie: skew is forbidden in layer '\(layerName)'"
            )
        }

        // Check for expressions in transform properties
        if let error = validateNoExpression(tr.p, propertyName: "position", layerName: layerName) {
            return error
        }
        if let error = validateNoExpression(tr.s, propertyName: "scale", layerName: layerName) {
            return error
        }
        if let error = validateNoExpression(tr.r, propertyName: "rotation", layerName: layerName) {
            return error
        }
        if let error = validateNoExpression(tr.a, propertyName: "anchor", layerName: layerName) {
            return error
        }
        if let error = validateNoExpression(tr.o, propertyName: "opacity", layerName: layerName) {
            return error
        }

        return nil
    }

    private static func validateNoExpression(_ property: LottieAnimatedProperty?, propertyName: String, layerName: String) -> ImportError? {
        if let prop = property, prop.x != nil {
            return .lottieUnsupported(
                message: "lottie: expressions are forbidden in '\(propertyName)' of layer '\(layerName)'"
            )
        }
        return nil
    }

    // MARK: - Masks Validation

    private static func validateMasks(_ masks: [LottieMask]?, layerName: String) -> ImportError? {
        guard let masks = masks else { return nil }

        for (index, mask) in masks.enumerated() {
            // Validate mode is supported (a, s, i)
            if let mode = mask.mode {
                guard ["a", "s", "i"].contains(mode) else {
                    return .lottieUnsupported(
                        message: "lottie: mask mode '\(mode)' is not supported in layer '\(layerName)' mask[\(index)]"
                    )
                }
            }
        }

        return nil
    }

    // MARK: - Shapes Validation

    private static func validateShapes(_ shapes: [LottieShapeItem]?, layerName: String) -> ImportError? {
        guard let shapes = shapes else { return nil }

        for shape in shapes {
            if let error = validateShapeItem(shape, layerName: layerName) {
                return error
            }
        }

        return nil
    }

    private static func validateShapeItem(_ item: LottieShapeItem, layerName: String) -> ImportError? {
        switch item.ty {
        case .group:
            // Validate nested items
            if let items = item.it {
                for nested in items {
                    if let error = validateShapeItem(nested, layerName: layerName) {
                        return error
                    }
                }
            }
            return nil

        case .shape, .rect, .ellipse, .fill, .transform:
            // Supported shape types
            return nil

        case .stroke, .gradientFill, .gradientStroke:
            return .lottieUnsupported(
                message: "lottie: stroke/gradient is forbidden in layer '\(layerName)'"
            )

        case .trim, .repeater:
            return .lottieUnsupported(
                message: "lottie: trim/repeater is forbidden in layer '\(layerName)'"
            )

        case .merge, .roundedCorners, .pucker, .twist, .offsetPath, .zigZag:
            return .lottieUnsupported(
                message: "lottie: shape modifier '\(item.ty.rawValue)' is not supported in layer '\(layerName)'"
            )
        }
    }

    // MARK: - Track Matte Validation

    private static func validateTrackMatte(_ layer: LottieLayer, allLayers: [LottieLayer]) -> ImportError? {
        guard let tt = layer.tt, tt != 0 else { return nil }

        // tt=1: alpha matte, tt=2: alpha inverted, tt=3: luma (FORBIDDEN)
        if tt == 3 || tt == 4 {
            return .lottieUnsupported(
                message: "lottie: luma matte is forbidden in layer '\(layer.nm ?? "unnamed")'"
            )
        }

        // Validate that matte layer exists (layer immediately above in stack)
        // In Lottie, track matte uses the layer above as matte source
        guard let layerIndex = allLayers.firstIndex(where: { $0.ind == layer.ind }) else {
            return nil
        }

        // Matte layer should be at index - 1 (in Lottie layer order)
        if layerIndex == 0 {
            return .animationInvalid(
                message: "lottie: layer '\(layer.nm ?? "unnamed")' has track matte but no matte layer above"
            )
        }

        return nil
    }

    // MARK: - Assets Validation

    private static func validateAssets(_ assets: [LottieAsset]?) -> ImportError? {
        guard let assets = assets else { return nil }

        var seenIds = Set<String>()
        for asset in assets {
            // Check for duplicate IDs
            if seenIds.contains(asset.id) {
                return .animationInvalid(
                    message: "lottie: duplicate asset id '\(asset.id)'"
                )
            }
            seenIds.insert(asset.id)

            // Validate image asset dimensions (PR#10-fix blocker 2b)
            if asset.isImage {
                guard let w = asset.w, let h = asset.h, w > 0, h > 0 else {
                    return .resourceInvalid(
                        message: "lottie: image asset '\(asset.id)' missing or invalid dimensions"
                    )
                }
            }

            // Validate precomp assets recursively (PR#10-fix blocker 2)
            // Validate layers without fake animation context - only check layer rules
            if let layers = asset.layers {
                if let error = validatePrecompLayers(layers, assetId: asset.id) {
                    return error
                }
            }
        }

        return nil
    }

    // MARK: - Precomp Layers Validation (without timing context)

    /// Validates precomp layers without animation timing context.
    /// Only checks: ind uniqueness, forbidden features, shapes, masks, expressions.
    /// Does NOT validate timing (ip/op relative to composition).
    private static func validatePrecompLayers(_ layers: [LottieLayer], assetId: String) -> ImportError? {
        var seenIndices = Set<Int>()

        for layer in layers {
            // Validate layer.ind is present
            guard let ind = layer.ind else {
                return .animationInvalid(
                    message: "lottie: precomp '\(assetId)' layer.ind is required, layer '\(layer.nm ?? "unnamed")' has no ind"
                )
            }

            // Check for duplicate indices
            if seenIndices.contains(ind) {
                return .animationInvalid(
                    message: "lottie: precomp '\(assetId)' duplicate layer index \(ind)"
                )
            }
            seenIndices.insert(ind)

            // Validate layer type
            if let error = validateLayerType(layer) {
                return error
            }

            // Validate blend mode (bm != 0 → FORBIDDEN)
            if let error = validateBlendMode(layer) {
                return error
            }

            // Validate time stretch (FORBIDDEN)
            if let error = validateTimeStretch(layer) {
                return error
            }

            // Validate transform (no skew)
            if let error = validateTransform(layer.ks, layerName: layer.nm ?? "layer_\(ind)") {
                return error
            }

            // Validate masks
            if let error = validateMasks(layer.masksProperties, layerName: layer.nm ?? "layer_\(ind)") {
                return error
            }

            // Validate shapes (for shape layers)
            if layer.ty == .shape {
                if let error = validateShapes(layer.shapes, layerName: layer.nm ?? "layer_\(ind)") {
                    return error
                }
            }

            // Validate parent reference exists within precomp
            if let parent = layer.parent {
                guard seenIndices.contains(parent) || layers.contains(where: { $0.ind == parent }) else {
                    return .animationInvalid(
                        message: "lottie: precomp '\(assetId)' layer '\(layer.nm ?? "unnamed")' references non-existent parent \(parent)"
                    )
                }
            }

            // Validate track matte within precomp
            if let error = validateTrackMatte(layer, allLayers: layers) {
                return error
            }
        }

        return nil
    }
}
