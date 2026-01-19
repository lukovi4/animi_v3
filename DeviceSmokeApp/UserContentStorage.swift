import Foundation
import UIKit
import ImageIO

/// PR#22: Storage for user content (photos) in app sandbox.
///
/// Contract:
/// - Files are copied to sandbox (not referenced)
/// - Orientation is normalized to upright (no EXIF reliance)
/// - URI scheme: sandbox://user/<filename>
public final class UserContentStorage {

    // MARK: - Singleton

    public static let shared = UserContentStorage()

    // MARK: - Properties

    private let fileManager = FileManager.default
    private let userContentDirectory: URL

    // MARK: - Init

    private init() {
        // Use Application Support/UserContent
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        userContentDirectory = appSupport.appendingPathComponent("UserContent", isDirectory: true)

        // Create directory if needed
        try? fileManager.createDirectory(at: userContentDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Public API

    /// Stores user image with orientation normalization.
    ///
    /// - Parameter image: UIImage from photo picker
    /// - Returns: (uri, width, height) or nil if failed
    ///
    /// Contract (MUST-2):
    /// - File is copied to sandbox
    /// - Orientation is normalized to upright
    /// - Returns sandbox://user/<filename> URI
    public func storeImage(_ image: UIImage) -> (uri: String, width: Int, height: Int)? {
        // 1. Normalize orientation (render to upright)
        guard let normalizedImage = normalizeOrientation(image) else {
            return nil
        }

        // 2. Get pixel dimensions (from CGImage, not UIImage size which may be scaled)
        guard let cgImage = normalizedImage.cgImage else {
            return nil
        }
        let width = cgImage.width
        let height = cgImage.height

        // 3. Generate unique filename
        let filename = "\(UUID().uuidString).png"
        let fileURL = userContentDirectory.appendingPathComponent(filename)

        // 4. Save as PNG
        guard let pngData = normalizedImage.pngData() else {
            return nil
        }

        do {
            try pngData.write(to: fileURL)
        } catch {
            print("[UserContentStorage] Failed to write image: \(error)")
            return nil
        }

        // 5. Return sandbox URI
        let uri = "sandbox://user/\(filename)"
        return (uri: uri, width: width, height: height)
    }

    /// Resolves sandbox://user/<filename> URI to file URL.
    ///
    /// - Parameter uri: URI in format sandbox://user/<filename>
    /// - Returns: File URL or nil if invalid URI or file doesn't exist
    public func resolveURI(_ uri: String) -> URL? {
        guard uri.hasPrefix("sandbox://user/") else {
            return nil
        }

        let filename = String(uri.dropFirst("sandbox://user/".count))
        let fileURL = userContentDirectory.appendingPathComponent(filename)

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        return fileURL
    }

    /// Loads CGImage from sandbox URI.
    ///
    /// - Parameter uri: URI in format sandbox://user/<filename>
    /// - Returns: CGImage or nil
    public func loadImage(uri: String) -> CGImage? {
        guard let fileURL = resolveURI(uri) else {
            return nil
        }

        guard let data = try? Data(contentsOf: fileURL),
              let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(imageSource) > 0,
              let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            return nil
        }

        return cgImage
    }

    /// Clears all user content from storage.
    public func clearAll() {
        try? fileManager.removeItem(at: userContentDirectory)
        try? fileManager.createDirectory(at: userContentDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Private Helpers

    /// Normalizes image orientation to upright (no EXIF reliance).
    private func normalizeOrientation(_ image: UIImage) -> UIImage? {
        // If already upright, return as-is
        guard image.imageOrientation != .up else {
            return image
        }

        // Render to new context with correct orientation
        guard let cgImage = image.cgImage else {
            return nil
        }

        let width = cgImage.width
        let height = cgImage.height

        // Determine output size based on orientation
        let outputSize: CGSize
        switch image.imageOrientation {
        case .left, .leftMirrored, .right, .rightMirrored:
            outputSize = CGSize(width: height, height: width)
        default:
            outputSize = CGSize(width: width, height: height)
        }

        // Create context
        guard let context = CGContext(
            data: nil,
            width: Int(outputSize.width),
            height: Int(outputSize.height),
            bitsPerComponent: cgImage.bitsPerComponent,
            bytesPerRow: 0,
            space: cgImage.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: cgImage.bitmapInfo.rawValue
        ) else {
            return nil
        }

        // Apply transform based on orientation
        context.concatenate(transformForOrientation(image.imageOrientation, size: CGSize(width: width, height: height)))

        // Draw image
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Create output image
        guard let outputCGImage = context.makeImage() else {
            return nil
        }

        return UIImage(cgImage: outputCGImage)
    }

    /// Returns transform to normalize image orientation.
    private func transformForOrientation(_ orientation: UIImage.Orientation, size: CGSize) -> CGAffineTransform {
        var transform = CGAffineTransform.identity

        switch orientation {
        case .down, .downMirrored:
            transform = transform.translatedBy(x: size.width, y: size.height)
            transform = transform.rotated(by: .pi)
        case .left, .leftMirrored:
            transform = transform.translatedBy(x: size.height, y: 0)
            transform = transform.rotated(by: .pi / 2)
        case .right, .rightMirrored:
            transform = transform.translatedBy(x: 0, y: size.width)
            transform = transform.rotated(by: -.pi / 2)
        default:
            break
        }

        switch orientation {
        case .upMirrored, .downMirrored:
            transform = transform.translatedBy(x: size.width, y: 0)
            transform = transform.scaledBy(x: -1, y: 1)
        case .leftMirrored, .rightMirrored:
            transform = transform.translatedBy(x: size.height, y: 0)
            transform = transform.scaledBy(x: -1, y: 1)
        default:
            break
        }

        return transform
    }
}
