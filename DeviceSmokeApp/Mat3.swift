//
//  Mat3.swift
//  DeviceSmokeApp
//
//  Created by PR#16: 2D Affine Transform Matrix
//

import Foundation
import CoreGraphics

/// 3x3 matrix for 2D affine transformations
/// Layout: row-major [a, b, tx, c, d, ty, 0, 0, 1]
/// | a  b  tx |
/// | c  d  ty |
/// | 0  0  1  |
struct Mat3 {
    var a: CGFloat   // scale X / rotation
    var b: CGFloat   // rotation / skew
    var tx: CGFloat  // translate X
    var c: CGFloat   // rotation / skew
    var d: CGFloat   // scale Y / rotation
    var ty: CGFloat  // translate Y

    static let identity = Mat3(a: 1, b: 0, tx: 0, c: 0, d: 1, ty: 0)

    init(a: CGFloat = 1, b: CGFloat = 0, tx: CGFloat = 0,
         c: CGFloat = 0, d: CGFloat = 1, ty: CGFloat = 0) {
        self.a = a
        self.b = b
        self.tx = tx
        self.c = c
        self.d = d
        self.ty = ty
    }

    // MARK: - Factory Methods

    /// Translation matrix
    static func translate(x: CGFloat, y: CGFloat) -> Mat3 {
        Mat3(a: 1, b: 0, tx: x, c: 0, d: 1, ty: y)
    }

    /// Scale matrix
    static func scale(x: CGFloat, y: CGFloat) -> Mat3 {
        Mat3(a: x, b: 0, tx: 0, c: 0, d: y, ty: 0)
    }

    /// Rotation matrix (radians)
    static func rotate(_ radians: CGFloat) -> Mat3 {
        let cos = Foundation.cos(radians)
        let sin = Foundation.sin(radians)
        return Mat3(a: cos, b: -sin, tx: 0, c: sin, d: cos, ty: 0)
    }

    // MARK: - Operations

    /// Matrix multiplication: self * other
    func multiply(_ other: Mat3) -> Mat3 {
        Mat3(
            a: a * other.a + b * other.c,
            b: a * other.b + b * other.d,
            tx: a * other.tx + b * other.ty + tx,
            c: c * other.a + d * other.c,
            d: c * other.b + d * other.d,
            ty: c * other.tx + d * other.ty + ty
        )
    }

    /// Transform a point
    func transform(point: CGPoint) -> CGPoint {
        CGPoint(
            x: a * point.x + b * point.y + tx,
            y: c * point.x + d * point.y + ty
        )
    }

    /// Transform the four corners of a rectangle
    func transform(rect: CGRect) -> [CGPoint] {
        let topLeft = CGPoint(x: rect.minX, y: rect.minY)
        let topRight = CGPoint(x: rect.maxX, y: rect.minY)
        let bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY)

        return [
            transform(point: topLeft),
            transform(point: topRight),
            transform(point: bottomRight),
            transform(point: bottomLeft)
        ]
    }

    /// Convert to CGAffineTransform
    var cgAffineTransform: CGAffineTransform {
        CGAffineTransform(a: a, b: c, c: b, d: d, tx: tx, ty: ty)
    }
}

// MARK: - Operator Overloads

extension Mat3 {
    static func * (lhs: Mat3, rhs: Mat3) -> Mat3 {
        lhs.multiply(rhs)
    }
}
