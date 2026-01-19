//
//  ImageResolver.swift
//  DeviceSmokeApp
//
//  Created by PR#17: Load real images from bundle:// URI
//

import UIKit
import CoreGraphics

/// Resolves and caches images from bundle:// URIs
final class ImageResolver {

    /// Base subdirectory in bundle where resources are located (e.g. "RealInputs")
    private let baseSubdirectory: String?

    /// In-memory cache for loaded images
    private var cache: [String: CGImage] = [:]

    init(baseSubdirectory: String? = nil) {
        self.baseSubdirectory = baseSubdirectory
    }

    // MARK: - Public API

    /// Resolve image from URI, using cache
    /// - Parameter uri: bundle:// URI string
    /// - Returns: CGImage if found and loaded, nil otherwise
    func resolveImage(uri: String) -> CGImage? {
        // Check cache first
        if let cached = cache[uri] {
            return cached
        }

        // Load from bundle
        guard let image = loadImage(uri: uri) else {
            return nil
        }

        // Cache and return
        cache[uri] = image
        return image
    }

    /// Clear the image cache
    func clearCache() {
        cache.removeAll()
    }

    // MARK: - Private

    /// Load image from bundle:// URI
    /// Format: bundle://<path> where path can contain subdirectories
    /// Example: bundle://images/foo.png -> subdirectory: "images", name: "foo", ext: "png"
    private func loadImage(uri: String) -> CGImage? {
        // Parse bundle:// URI
        guard uri.hasPrefix("bundle://") else {
            return nil
        }

        let path = String(uri.dropFirst("bundle://".count))
        guard !path.isEmpty else {
            return nil
        }

        // Split path into subdirectory and filename
        let (subdirFromPath, filename) = splitPath(path)

        // Split filename into name and extension
        let (name, ext) = splitFilename(filename)

        guard !name.isEmpty else {
            return nil
        }

        // Build full subdirectory by combining base + path subdirectory
        let fullSubdirectory = buildFullSubdirectory(subdirFromPath)

        // Resolve URL in bundle
        let url: URL?
        if let subdir = fullSubdirectory {
            url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdir)
        } else {
            url = Bundle.main.url(forResource: name, withExtension: ext)
        }

        guard let fileURL = url else {
            return nil
        }

        // Load image
        guard let uiImage = UIImage(contentsOfFile: fileURL.path) else {
            return nil
        }

        return uiImage.cgImage
    }

    /// Split path into subdirectory and filename
    /// Example: "images/foo.png" -> ("images", "foo.png")
    /// Example: "foo.png" -> (nil, "foo.png")
    private func splitPath(_ path: String) -> (subdir: String?, filename: String) {
        guard let lastSlash = path.lastIndex(of: "/") else {
            return (nil, path)
        }

        let subdir = String(path[..<lastSlash])
        let filename = String(path[path.index(after: lastSlash)...])

        return (subdir.isEmpty ? nil : subdir, filename)
    }

    /// Split filename into name and extension
    /// Example: "foo.png" -> ("foo", "png")
    /// Example: "foo" -> ("foo", nil)
    private func splitFilename(_ filename: String) -> (name: String, ext: String?) {
        guard let lastDot = filename.lastIndex(of: ".") else {
            return (filename, nil)
        }

        let name = String(filename[..<lastDot])
        let ext = String(filename[filename.index(after: lastDot)...])

        return (name, ext.isEmpty ? nil : ext)
    }

    /// Build full subdirectory by combining base + path subdirectory
    private func buildFullSubdirectory(_ subdirFromPath: String?) -> String? {
        switch (baseSubdirectory, subdirFromPath) {
        case (nil, nil):
            return nil
        case (let base?, nil):
            return base
        case (nil, let subdir?):
            return subdir
        case (let base?, let subdir?):
            return "\(base)/\(subdir)"
        }
    }
}
