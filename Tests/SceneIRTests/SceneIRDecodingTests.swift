import XCTest
@testable import SceneIR
@testable import CoreTypes

final class SceneIRDecodingTests: XCTestCase {

    // MARK: - Mask Decoding Tests

    /// A2: Test that mask without inv field decodes successfully with inv = nil (treated as false)
    func testDecodeMask_WithoutInv_DecodesSuccessfully() throws {
        let json = """
        {
            "op": "add",
            "path": {
                "t": "path",
                "v": {
                    "c": true,
                    "p": [[0, 0], [100, 0], [100, 100], [0, 100]],
                    "i": [[0, 0], [0, 0], [0, 0], [0, 0]],
                    "o": [[0, 0], [0, 0], [0, 0], [0, 0]]
                }
            }
        }
        """

        let data = json.data(using: .utf8)!
        let decoder = JSONDecoder()
        let mask = try decoder.decode(Mask.self, from: data)

        XCTAssertEqual(mask.op, .add)
        XCTAssertNil(mask.inv)
        XCTAssertFalse(mask.isInverted)
        XCTAssertNotNil(mask.path.v)
    }

    /// Test that mask with inv:true decodes correctly
    func testDecodeMask_WithInvTrue_DecodesCorrectly() throws {
        let json = """
        {
            "op": "subtract",
            "path": {
                "t": "path",
                "v": {
                    "c": true,
                    "p": [[0, 0]],
                    "i": [[0, 0]],
                    "o": [[0, 0]]
                }
            },
            "inv": true
        }
        """

        let data = json.data(using: .utf8)!
        let decoder = JSONDecoder()
        let mask = try decoder.decode(Mask.self, from: data)

        XCTAssertEqual(mask.op, .subtract)
        XCTAssertEqual(mask.inv, true)
        XCTAssertTrue(mask.isInverted)
    }

    /// Test that mask with inv:false decodes correctly
    func testDecodeMask_WithInvFalse_DecodesCorrectly() throws {
        let json = """
        {
            "op": "intersect",
            "path": {
                "t": "path",
                "v": {
                    "c": true,
                    "p": [[0, 0]],
                    "i": [[0, 0]],
                    "o": [[0, 0]]
                }
            },
            "inv": false
        }
        """

        let data = json.data(using: .utf8)!
        let decoder = JSONDecoder()
        let mask = try decoder.decode(Mask.self, from: data)

        XCTAssertEqual(mask.op, .intersect)
        XCTAssertEqual(mask.inv, false)
        XCTAssertFalse(mask.isInverted)
    }

    /// Test node with masks without inv decodes successfully
    func testDecodeNode_WithMasksWithoutInv_DecodesSuccessfully() throws {
        let json = """
        {
            "version": 1,
            "requires": ["core.v1"],
            "canvas": { "width": 1080, "height": 1920, "fps": 30, "frameCount": 90 },
            "nodes": [
                {
                    "id": "node1",
                    "ty": "image",
                    "res": "img_001",
                    "in": 0,
                    "out": 90,
                    "masks": [
                        {
                            "op": "add",
                            "path": {
                                "t": "path",
                                "v": {
                                    "c": true,
                                    "p": [[0, 0], [100, 0], [100, 100], [0, 100]],
                                    "i": [[0, 0], [0, 0], [0, 0], [0, 0]],
                                    "o": [[0, 0], [0, 0], [0, 0], [0, 0]]
                                }
                            }
                        }
                    ]
                }
            ],
            "renderOrder": ["node1"],
            "resources": {
                "images": {
                    "img_001": { "w": 100, "h": 100, "uri": "bundle://test.png", "cs": "srgb", "alpha": "straight" }
                }
            }
        }
        """

        let data = json.data(using: .utf8)!
        let decoder = JSONDecoder()
        let sceneIR = try decoder.decode(SceneIR.self, from: data)

        XCTAssertEqual(sceneIR.nodes.count, 1)
        XCTAssertNotNil(sceneIR.nodes.first?.masks)
        XCTAssertEqual(sceneIR.nodes.first?.masks?.count, 1)

        let mask = sceneIR.nodes.first?.masks?.first
        XCTAssertNil(mask?.inv)
        XCTAssertFalse(mask?.isInverted ?? true)
    }
}
