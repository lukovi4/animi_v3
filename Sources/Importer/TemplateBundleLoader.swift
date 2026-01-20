import Foundation
import CoreTypes
import TemplateSpec
import SceneIR
import LottieImport

#if canImport(ImageIO)
import ImageIO
#endif

// MARK: - TemplateBundleLoader

/// PR#26: Shared loader for template bundle operations.
/// Single source of truth for bundle structure and resource resolution.
/// Used by both TemplateBundleImporter (production) and TemplateSmokeRunner (diagnostics).
public enum TemplateBundleLoader {

    // MARK: - Bundle Structure Contract

    /// Template bundle structure:
    /// ```
    /// <bundle>/
    ///   template.json              <- Main template file (required)
    ///   <relative-path>            <- Resource files (animations, images)
    /// ```
    ///
    /// **PR#27:** Resource paths in `template.resources` are relative paths from bundle root.
    /// Recommended convention: `animations/<file>.json`, `images/<file>.png`
    /// but any relative path is allowed (no traversal, no absolute paths).

    /// Fixed filename for template in bundle root.
    public static let templateFilename = "template.json"

    // MARK: - Load Template

    /// Loads and decodes template.json from bundle root.
    /// - Parameter bundleURL: Path to bundle folder.
    /// - Returns: Decoded Template or ImportError.
    public static func loadTemplate(bundleURL: URL) -> Result<Template, ImportError> {
        let templateURL = bundleURL.appendingPathComponent(templateFilename)

        // Load file
        let data: Data
        do {
            data = try Data(contentsOf: templateURL)
        } catch {
            return .failure(.templateInvalid(
                message: "Could not load \(templateFilename): \(error.localizedDescription)"
            ))
        }

        // Decode
        do {
            let template = try JSONDecoder().decode(Template.self, from: data)
            return .success(template)
        } catch {
            return .failure(.templateInvalid(
                message: "Could not decode \(templateFilename): \(error)"
            ))
        }
    }

    // MARK: - Resource Resolution

    /// Result of resource resolution for a scene.
    public struct ResolvedResources {
        /// Loaded images (imageId -> ImageInfo with dimensions).
        public let images: [String: ImageInfo]

        /// Compiled Lottie animations (animationId -> SceneIR).
        public let animations: [String: SceneIR]

        public init(images: [String: ImageInfo] = [:], animations: [String: SceneIR] = [:]) {
            self.images = images
            self.animations = animations
        }
    }

    /// Resolves and loads all resources for a scene.
    ///
    /// **Contract (PR#26-fixup2):** Resource paths in template.resources are relative
    /// paths from bundleURL. Both basenames (`anim-1.json`) and relative paths
    /// (`animations/anim-1.json`) are allowed. Path traversal (`..`) and absolute
    /// paths are rejected for security.
    ///
    /// - Parameters:
    ///   - scene: Scene containing resource references.
    ///   - bundleURL: Path to bundle folder.
    /// - Returns: ResolvedResources or ImportError.
    public static func resolveResources(
        scene: Scene,
        bundleURL: URL
    ) -> Result<ResolvedResources, ImportError> {
        // 1. Load images
        var loadedImages: [String: ImageInfo] = [:]
        if let images = scene.resources.images {
            for (imageId, relativePath) in images {
                // PR#26-fixup2: Validate path is safe (no traversal, no absolute)
                if let error = validateRelativePath(relativePath, resourceType: "Image", resourceId: imageId) {
                    return .failure(error)
                }

                // Resolve directly: bundleURL + relativePath
                let imageURL = bundleURL.appendingPathComponent(relativePath)

                // Extract filename from path for ImageInfo
                let filename = (relativePath as NSString).lastPathComponent

                switch loadAndValidateImage(url: imageURL, imageId: imageId, filename: filename) {
                case .success(let info):
                    loadedImages[imageId] = info
                case .failure(let error):
                    return .failure(error)
                }
            }
        }

        // 2. Load and compile animations
        var compiledAnimations: [String: SceneIR] = [:]
        for (animationId, relativePath) in scene.resources.animations {
            // PR#26-fixup2: Validate path is safe (no traversal, no absolute)
            if let error = validateRelativePath(relativePath, resourceType: "Animation", resourceId: animationId) {
                return .failure(error)
            }

            // Resolve directly: bundleURL + relativePath
            let animationURL = bundleURL.appendingPathComponent(relativePath)

            switch loadAndCompileAnimation(url: animationURL, animationId: animationId) {
            case .success(let sceneIR):
                compiledAnimations[animationId] = sceneIR
            case .failure(let error):
                return .failure(error)
            }
        }

        return .success(ResolvedResources(images: loadedImages, animations: compiledAnimations))
    }

    // MARK: - Path Validation

    /// Validates that a resource path is safe (no traversal, no absolute paths).
    ///
    /// **PR#27:** Validates path by components to avoid false positives (e.g., `a..b.json` is valid).
    /// **PR#28:** Added rejection of empty components (`//`) and trailing slash.
    ///
    /// Rejects:
    /// - Empty path
    /// - Path components `.` or `..` (traversal)
    /// - Empty path components (`a//b.json`)
    /// - Trailing slash (`animations/`)
    /// - Backslash `\` (Windows path separator, security risk)
    /// - Absolute paths: starts with `/` or `~`
    /// - Windows drive letters: `C:` pattern (regex `^[A-Za-z]:`)
    ///
    /// - Parameters:
    ///   - path: The relative path to validate.
    ///   - resourceType: "Image" or "Animation" for error messages.
    ///   - resourceId: Resource identifier for error messages.
    /// - Returns: ImportError if invalid, nil if valid.
    /// PR#27: Made internal for testability
    static func validateRelativePath(
        _ path: String,
        resourceType: String,
        resourceId: String
    ) -> ImportError? {
        // Empty path is invalid
        guard !path.isEmpty else {
            return .templateInvalid(
                message: "\(resourceType) '\(resourceId)' has empty path"
            )
        }

        // Reject backslash (Windows path separator, security/portability)
        if path.contains("\\") {
            return .templateInvalid(
                message: "\(resourceType) '\(resourceId)' path '\(path)' contains forbidden backslash '\\'"
            )
        }

        // Reject absolute paths (starts with / or ~)
        if path.hasPrefix("/") || path.hasPrefix("~") {
            return .templateInvalid(
                message: "\(resourceType) '\(resourceId)' path '\(path)' must be relative, not absolute"
            )
        }

        // PR#28: Reject trailing slash (indicates directory, not file)
        if path.hasSuffix("/") {
            return .templateInvalid(
                message: "\(resourceType) '\(resourceId)' path '\(path)' has trailing slash (must be a file, not directory)"
            )
        }

        // Reject Windows drive letters (e.g., C:, D:)
        if path.count >= 2 {
            let firstChar = path.first!
            let secondChar = path[path.index(path.startIndex, offsetBy: 1)]
            if secondChar == ":" && ((firstChar >= "A" && firstChar <= "Z") || (firstChar >= "a" && firstChar <= "z")) {
                return .templateInvalid(
                    message: "\(resourceType) '\(resourceId)' path '\(path)' must be relative, not absolute (Windows drive letter)"
                )
            }
        }

        // Reject path traversal by checking components (. and ..)
        // Split by "/" manually (URL normalizes and removes . and ..)
        let components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        for (index, component) in components.enumerated() {
            if component == ".." {
                return .templateInvalid(
                    message: "\(resourceType) '\(resourceId)' path '\(path)' contains forbidden traversal '..'"
                )
            }
            if component == "." {
                return .templateInvalid(
                    message: "\(resourceType) '\(resourceId)' path '\(path)' contains forbidden component '.'"
                )
            }
            // PR#28: Reject empty components (e.g., a//b.json)
            // Skip first component check (leading slash already handled above)
            if component.isEmpty && index > 0 {
                return .templateInvalid(
                    message: "\(resourceType) '\(resourceId)' path '\(path)' contains empty component (double slash)"
                )
            }
        }

        return nil
    }

    // MARK: - Image Loading

    /// Loads and validates a single image file.
    /// - Parameters:
    ///   - url: Path to image file.
    ///   - imageId: Image identifier for error messages.
    ///   - filename: Original filename for ImageInfo.
    /// - Returns: ImageInfo or ImportError.
    public static func loadAndValidateImage(
        url: URL,
        imageId: String,
        filename: String
    ) -> Result<ImageInfo, ImportError> {
        // Load file
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return .failure(.resourceMissing(
                message: "Image '\(imageId)' not found at \(url.path)"
            ))
        }

        // Validate and extract dimensions
        return validateAndExtractImageInfo(data: data, filename: filename, imagePath: url.path)
    }

    // MARK: - Animation Loading

    /// Loads, validates, and compiles a single Lottie animation.
    /// - Parameters:
    ///   - url: Path to Lottie JSON file.
    ///   - animationId: Animation identifier for error messages.
    /// - Returns: Compiled SceneIR or ImportError.
    public static func loadAndCompileAnimation(
        url: URL,
        animationId: String
    ) -> Result<SceneIR, ImportError> {
        // Load file
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return .failure(.animationMissing(
                message: "Animation '\(animationId)' not found at \(url.path)"
            ))
        }

        // Decode Lottie
        let lottie: LottieAnimation
        do {
            lottie = try JSONDecoder().decode(LottieAnimation.self, from: data)
        } catch {
            return .failure(.animationInvalid(
                message: "Animation '\(animationId)' decode failed: \(error)"
            ))
        }

        // Validate Lottie
        switch LottieValidator.validate(lottie) {
        case .success:
            break
        case .failure(let error):
            // Wrap with animationId context
            return .failure(.animationInvalid(
                message: "Animation '\(animationId)': \(error.message)"
            ))
        }

        // Compile Lottie -> SceneIR
        switch LottieToSceneIRCompiler.compile(lottie) {
        case .success(let sceneIR):
            return .success(sceneIR)
        case .failure(let error):
            // Wrap with animationId context
            return .failure(.compileFailed(
                message: "Animation '\(animationId)': \(error.message)"
            ))
        }
    }

    // MARK: - Image Validation (shared with SmokeRunner)

    /// Validates image data and extracts dimensions.
    /// - Apple platforms: Uses ImageIO for real decode validation.
    /// - Non-Apple platforms: Falls back to magic-bytes + header parsing.
    public static func validateAndExtractImageInfo(
        data: Data,
        filename: String,
        imagePath: String
    ) -> Result<ImageInfo, ImportError> {
        #if canImport(ImageIO)
        return validateWithImageIO(data: data, filename: filename, imagePath: imagePath)
        #else
        return validateWithFallback(data: data, filename: filename, imagePath: imagePath)
        #endif
    }

    #if canImport(ImageIO)
    private static func validateWithImageIO(
        data: Data,
        filename: String,
        imagePath: String
    ) -> Result<ImageInfo, ImportError> {
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil) else {
            return .failure(.resourceInvalid(
                message: "Image at \(imagePath) could not be decoded (invalid format or corrupted)"
            ))
        }

        guard CGImageSourceGetCount(imageSource) > 0 else {
            return .failure(.resourceInvalid(
                message: "Image at \(imagePath) contains no image data"
            ))
        }

        guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any] else {
            return .failure(.resourceInvalid(
                message: "Image at \(imagePath) has no readable properties"
            ))
        }

        guard let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            return .failure(.resourceInvalid(
                message: "Image at \(imagePath) has no pixel dimensions"
            ))
        }

        guard width > 0, height > 0 else {
            return .failure(.resourceInvalid(
                message: "Image at \(imagePath) has invalid dimensions (\(width)x\(height))"
            ))
        }

        return .success(ImageInfo(width: width, height: height, filename: filename))
    }
    #endif

    private static func validateWithFallback(
        data: Data,
        filename: String,
        imagePath: String
    ) -> Result<ImageInfo, ImportError> {
        guard data.count >= 24 else {
            return .failure(.resourceInvalid(
                message: "Image at \(imagePath) is too small to be valid"
            ))
        }

        let bytes = [UInt8](data)

        // Try PNG
        let pngMagic: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        if Array(bytes.prefix(8)) == pngMagic {
            let width = Int(bytes[16]) << 24 | Int(bytes[17]) << 16 | Int(bytes[18]) << 8 | Int(bytes[19])
            let height = Int(bytes[20]) << 24 | Int(bytes[21]) << 16 | Int(bytes[22]) << 8 | Int(bytes[23])
            if width > 0 && height > 0 {
                return .success(ImageInfo(width: width, height: height, filename: filename))
            }
            return .failure(.resourceInvalid(
                message: "PNG at \(imagePath) has invalid dimensions (\(width)x\(height))"
            ))
        }

        // Try JPEG
        if bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF {
            var i = 2
            while i < bytes.count - 9 {
                if bytes[i] == 0xFF {
                    let marker = bytes[i + 1]
                    if marker == 0xC0 || marker == 0xC2 {
                        let height = Int(bytes[i + 5]) << 8 | Int(bytes[i + 6])
                        let width = Int(bytes[i + 7]) << 8 | Int(bytes[i + 8])
                        if width > 0 && height > 0 {
                            return .success(ImageInfo(width: width, height: height, filename: filename))
                        }
                        return .failure(.resourceInvalid(
                            message: "JPEG at \(imagePath) has invalid dimensions (\(width)x\(height))"
                        ))
                    }
                    if marker != 0x00 && marker != 0xFF && marker != 0xD8 && marker != 0xD9 {
                        let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
                        i += 2 + length
                    } else {
                        i += 1
                    }
                } else {
                    i += 1
                }
            }
            return .failure(.resourceInvalid(
                message: "JPEG at \(imagePath) has no readable dimensions"
            ))
        }

        return .failure(.resourceInvalid(
            message: "Image at \(imagePath) is not a recognized format (PNG/JPEG supported)"
        ))
    }
}
