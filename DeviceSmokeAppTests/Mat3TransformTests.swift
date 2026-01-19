//
//  Mat3TransformTests.swift
//  DeviceSmokeAppTests
//
//  PR#23-fixup MUST-3: XCTest for transform math with real parent-child chain.
//

import Testing
@testable import DeviceSmokeApp

/// PR#23-fixup: Tests for Mat3 transform math.
///
/// These tests verify the transform calculation matches the PreviewCanvas
/// implementation where canvasScale is applied ONCE at root level.
struct Mat3TransformTests {

    /// Test: Parent-child transform chain with anchor and scale.
    ///
    /// Scenario (from real template):
    /// - canvasScale = 0.3 (applied once at root)
    /// - parent (mb_block-1): p=[300, 350], s=[1,1], a=[0,0]
    /// - child (img_block-1): p=[0, 0], s=[0.1, 0.1], a=[500, 500]
    ///
    /// Expected child world transform:
    /// - tx = (300 - 500*0.1) * 0.3 = (300 - 50) * 0.3 = 250 * 0.3 = 75
    /// - ty = (350 - 500*0.1) * 0.3 = (350 - 50) * 0.3 = 300 * 0.3 = 90
    @Test func parentChildTransformWithAnchorAndScale() {
        let canvasScale: CGFloat = 0.3

        // Root transform: canvasScale applied ONCE here
        let rootTransform = Mat3.scale(x: canvasScale, y: canvasScale)

        // Parent (mb_block-1): p=[300, 350], s=[1,1], a=[0,0]
        // local = T(p) * R * S * T(-a) = T(300,350) * I * I * I
        let parentLocal = Mat3.translate(x: 300, y: 350)
        let parentWorld = rootTransform * parentLocal

        // Child (img_block-1): p=[0, 0], s=[0.1, 0.1], a=[500, 500]
        // local = T(p) * R * S * T(-a) = I * I * S(0.1,0.1) * T(-500,-500)
        let childT = Mat3.translate(x: 0, y: 0)
        let childR = Mat3.rotate(0)
        let childS = Mat3.scale(x: 0.1, y: 0.1)
        let childA = Mat3.translate(x: -500, y: -500)
        let childLocal = childT * childR * childS * childA
        let childWorld = parentWorld * childLocal

        // Expected values
        let expectedTx: CGFloat = (300 - 500 * 0.1) * canvasScale  // 75
        let expectedTy: CGFloat = (350 - 500 * 0.1) * canvasScale  // 90

        // Verify translation
        let tolerance: CGFloat = 0.001
        #expect(abs(childWorld.tx - expectedTx) < tolerance,
                "tx: expected \(expectedTx), got \(childWorld.tx)")
        #expect(abs(childWorld.ty - expectedTy) < tolerance,
                "ty: expected \(expectedTy), got \(childWorld.ty)")

        // Verify scale components (should be canvasScale * childScale = 0.3 * 0.1 = 0.03)
        let expectedScale: CGFloat = canvasScale * 0.1  // 0.03
        #expect(abs(childWorld.a - expectedScale) < tolerance,
                "scale.a: expected \(expectedScale), got \(childWorld.a)")
        #expect(abs(childWorld.d - expectedScale) < tolerance,
                "scale.d: expected \(expectedScale), got \(childWorld.d)")
    }

    /// Test: Deep hierarchy doesn't accumulate canvasScale multiple times.
    ///
    /// With canvasScale at root only, a 3-level hierarchy should have
    /// scale = canvasScale * s1 * s2 * s3, NOT canvasScale^3.
    @Test func deepHierarchyNoCanvasScaleAccumulation() {
        let canvasScale: CGFloat = 0.5

        // Root transform: canvasScale applied ONCE
        let rootTransform = Mat3.scale(x: canvasScale, y: canvasScale)

        // Level 1: s=[1,1] (default)
        let level1Local = Mat3.translate(x: 100, y: 100)
        let level1World = rootTransform * level1Local

        // Level 2: s=[1,1] (default)
        let level2Local = Mat3.translate(x: 50, y: 50)
        let level2World = level1World * level2Local

        // Level 3: s=[0.5, 0.5]
        let level3S = Mat3.scale(x: 0.5, y: 0.5)
        let level3Local = level3S
        let level3World = level2World * level3Local

        // Expected scale at level 3: canvasScale * 1 * 1 * 0.5 = 0.25
        // NOT canvasScale^3 * 0.5 = 0.0625
        let expectedScale: CGFloat = canvasScale * 0.5  // 0.25
        let wrongScale: CGFloat = canvasScale * canvasScale * canvasScale * 0.5  // 0.0625

        let tolerance: CGFloat = 0.001
        #expect(abs(level3World.a - expectedScale) < tolerance,
                "scale should be \(expectedScale), not \(wrongScale), got \(level3World.a)")
    }

    /// Test: Anchor is scaled through S matrix, not separately.
    ///
    /// When anchor=[100,100] and scale=[0.5,0.5], the anchor offset
    /// in world space should be -100*0.5 = -50, not -100.
    @Test func anchorScaledThroughSMatrix() {
        let canvasScale: CGFloat = 1.0  // Ignore canvasScale for this test

        let rootTransform = Mat3.scale(x: canvasScale, y: canvasScale)

        // Node at origin with anchor and scale
        // p=[0,0], s=[0.5,0.5], a=[100,100]
        let nodeT = Mat3.translate(x: 0, y: 0)
        let nodeR = Mat3.rotate(0)
        let nodeS = Mat3.scale(x: 0.5, y: 0.5)
        let nodeA = Mat3.translate(x: -100, y: -100)

        // M = root * T(p) * R * S * T(-a)
        let nodeWorld = rootTransform * nodeT * nodeR * nodeS * nodeA

        // Expected: anchor offset is scaled by S
        // tx = 0 + (-100) * 0.5 = -50
        // ty = 0 + (-100) * 0.5 = -50
        let expectedTx: CGFloat = -50
        let expectedTy: CGFloat = -50

        let tolerance: CGFloat = 0.001
        #expect(abs(nodeWorld.tx - expectedTx) < tolerance,
                "tx: expected \(expectedTx), got \(nodeWorld.tx)")
        #expect(abs(nodeWorld.ty - expectedTy) < tolerance,
                "ty: expected \(expectedTy), got \(nodeWorld.ty)")
    }
}
