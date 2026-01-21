//
//  ResourceContext.swift
//  DeviceSmokeApp
//
//  PR#32: Unified resource context for nested precomp rendering.
//

import Foundation
import SceneIR

// MARK: - PR#32: Resource Context

/// Unified resource context for nested precomp rendering.
/// Contains merged resources from all ancestor sceneIRs.
/// Merge policy: local overrides parent (local wins).
internal struct ResourceContext {
    var images: [String: ImageResource]
    var precomps: [String: PrecompResource]

    // MARK: - Factory

    /// Empty context (for initial state)
    static let empty = ResourceContext(images: [:], precomps: [:])

    /// Create context from SceneIR resources.
    /// Handles nil resources gracefully (INV-1).
    static func from(sceneIR: SceneIR) -> ResourceContext {
        ResourceContext(
            images: sceneIR.resources?.images ?? [:],
            precomps: sceneIR.resources?.precomps ?? [:]
        )
    }

    // MARK: - Merge API

    /// Main API: Merge parent context with sceneIR's local resources.
    /// Policy: local wins (local resources override parent).
    /// Used by renderSceneIR (release path).
    func merged(with sceneIR: SceneIR) -> ResourceContext {
        let local = ResourceContext.from(sceneIR: sceneIR)
        return merged(with: local)
    }

    /// Helper: Merge parent context with local context.
    /// Policy: local wins (local resources override parent).
    /// Used for tests (avoids SceneIR fixtures).
    func merged(with local: ResourceContext) -> ResourceContext {
        var result = self
        result.images.merge(local.images) { _, new in new }
        result.precomps.merge(local.precomps) { _, new in new }
        return result
    }
}
