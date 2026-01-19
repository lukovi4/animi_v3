import XCTest
@testable import SceneIR

final class SceneIRCanonicalizerTests: XCTestCase {

    // MARK: - Fixture Loading

    private func loadFixture(_ name: String) throws -> Data {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw NSError(domain: "TestError", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Fixture not found: \(name).json"
            ])
        }
        return try Data(contentsOf: url)
    }

    private func parseSceneIR(_ name: String) throws -> SceneIR {
        let data = try loadFixture(name)
        let decoder = JSONDecoder()
        return try decoder.decode(SceneIR.self, from: data)
    }

    // MARK: - Nodes Sorting Tests

    func testNodesSortedById() throws {
        let sceneIR = try parseSceneIR("valid_unsorted_for_canonicalization")

        // Original order: z-node, a-node, m-node
        XCTAssertEqual(sceneIR.nodes[0].id, "z-node")
        XCTAssertEqual(sceneIR.nodes[1].id, "a-node")
        XCTAssertEqual(sceneIR.nodes[2].id, "m-node")

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // After canonicalization: a-node, m-node, z-node
        XCTAssertEqual(canonicalized.nodes[0].id, "a-node")
        XCTAssertEqual(canonicalized.nodes[1].id, "m-node")
        XCTAssertEqual(canonicalized.nodes[2].id, "z-node")
    }

    // MARK: - RenderOrder Tests

    /// PR#18: Canonicalizer no longer auto-generates renderOrder
    func testRenderOrderPreservedWhenEmpty() throws {
        let sceneIR = try parseSceneIR("valid_unsorted_for_canonicalization")

        // Original renderOrder is empty
        XCTAssertTrue(sceneIR.renderOrder.isEmpty)

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // PR#18: After canonicalization, empty renderOrder stays empty
        XCTAssertTrue(canonicalized.renderOrder.isEmpty)
    }

    func testRenderOrderPreservedWhenNotEmpty() throws {
        let sceneIR = try parseSceneIR("valid_sceneir")

        // Original renderOrder is not empty
        let originalRenderOrder = sceneIR.renderOrder
        XCTAssertFalse(originalRenderOrder.isEmpty)

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // After canonicalization: renderOrder is preserved
        XCTAssertEqual(canonicalized.renderOrder, originalRenderOrder)
    }

    func testRenderOrderPreservedEvenIfUnsortedOrRandom() {
        // PR#6: canonicalizer must NOT change non-empty renderOrder, even if "unsorted"
        // This guarantees canonicalizer doesn't "improve" semantics

        // Create nodes: a, b, c
        let nodeA = SceneIRNode(id: "a", ty: .null)
        let nodeB = SceneIRNode(id: "b", ty: .null)
        let nodeC = SceneIRNode(id: "c", ty: .null)

        // renderOrder is deliberately "random": c, a, b (not matching sorted node ids)
        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 300),
            nodes: [nodeA, nodeB, nodeC],
            renderOrder: ["c", "a", "b"]
        )

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // renderOrder must NOT change - preserved exactly as provided
        XCTAssertEqual(canonicalized.renderOrder, ["c", "a", "b"])

        // But nodes should be sorted by id
        XCTAssertEqual(canonicalized.nodes[0].id, "a")
        XCTAssertEqual(canonicalized.nodes[1].id, "b")
        XCTAssertEqual(canonicalized.nodes[2].id, "c")
    }

    // MARK: - Determinism Tests

    func testCanonicalizationIsDeterministic() throws {
        let sceneIR = try parseSceneIR("valid_unsorted_for_canonicalization")

        let canonicalized1 = SceneIRCanonicalizer.canonicalize(sceneIR)
        let canonicalized2 = SceneIRCanonicalizer.canonicalize(sceneIR)

        // Two canonicalizations of the same input should be identical
        XCTAssertEqual(canonicalized1, canonicalized2)
    }

    func testCanonicalizationProducesSameJsonOutput() throws {
        let sceneIR = try parseSceneIR("valid_unsorted_for_canonicalization")

        let canonicalized1 = SceneIRCanonicalizer.canonicalize(sceneIR)
        let canonicalized2 = SceneIRCanonicalizer.canonicalize(sceneIR)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        let json1 = try encoder.encode(canonicalized1)
        let json2 = try encoder.encode(canonicalized2)

        XCTAssertEqual(json1, json2)
    }

    // MARK: - Keyframes Sorting Tests

    func testKeyframesSortedByFrame() {
        // Create a track with unsorted keyframes
        let track = TrackFloat(
            t: "float",
            v: nil,
            k: [
                KeyframeFloat(f: 100, v: 1.0),
                KeyframeFloat(f: 0, v: 0.0),
                KeyframeFloat(f: 50, v: 0.5)
            ]
        )

        let transform = NodeTransform(o: track)
        let node = SceneIRNode(
            id: "test",
            ty: .null,
            tr: transform
        )

        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 300),
            nodes: [node],
            renderOrder: ["test"]
        )

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // Keyframes should be sorted by frame
        let keyframes = canonicalized.nodes[0].tr?.o?.k
        XCTAssertNotNil(keyframes)
        XCTAssertEqual(keyframes?[0].f, 0)
        XCTAssertEqual(keyframes?[1].f, 50)
        XCTAssertEqual(keyframes?[2].f, 100)
    }

    func testTrackColorKeyframesSortedByFrame() {
        // Create a TrackColor with unsorted keyframes
        let colorTrack = TrackColor(
            t: "color",
            v: nil,
            k: [
                KeyframeColor(f: 100, v: [1, 0, 0, 1]),
                KeyframeColor(f: 0, v: [0, 0, 0, 1]),
                KeyframeColor(f: 50, v: [0.5, 0.5, 0.5, 1])
            ]
        )

        let fill = FillSpec(color: colorTrack, opacity: nil)
        let pathValue = PathValue(
            c: true,
            p: [[0, 0], [100, 0], [100, 100], [0, 100]],
            i: [[0, 0], [0, 0], [0, 0], [0, 0]],
            o: [[0, 0], [0, 0], [0, 0], [0, 0]]
        )
        let path = TrackPath(t: "path", v: pathValue, k: nil)
        let shapePayload = ShapePayload(path: path, fill: fill)

        let node = SceneIRNode(
            id: "shape-test",
            ty: .shape,
            payload: .shape(shapePayload)
        )

        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 300),
            nodes: [node],
            renderOrder: ["shape-test"]
        )

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // Get keyframes from shape payload
        guard let payload = canonicalized.nodes[0].payload,
              case .shape(let shapePayload) = payload,
              let fill = shapePayload.fill,
              let keyframes = fill.color.k else {
            XCTFail("Expected shape with fill and color keyframes")
            return
        }

        // Keyframes should be sorted by frame
        XCTAssertEqual(keyframes[0].f, 0)
        XCTAssertEqual(keyframes[1].f, 50)
        XCTAssertEqual(keyframes[2].f, 100)
    }

    // MARK: - PR#4: TrackPath Keyframes Sorting Test

    func testTrackPathKeyframesSortedByFrame() {
        // Create path keyframes with unsorted frames
        let pathValue1 = PathValue(
            c: true,
            p: [[0, 0], [100, 0], [100, 100], [0, 100]],
            i: [[0, 0], [0, 0], [0, 0], [0, 0]],
            o: [[0, 0], [0, 0], [0, 0], [0, 0]]
        )
        let pathValue2 = PathValue(
            c: true,
            p: [[10, 10], [110, 10], [110, 110], [10, 110]],
            i: [[0, 0], [0, 0], [0, 0], [0, 0]],
            o: [[0, 0], [0, 0], [0, 0], [0, 0]]
        )
        let pathValue3 = PathValue(
            c: true,
            p: [[20, 20], [120, 20], [120, 120], [20, 120]],
            i: [[0, 0], [0, 0], [0, 0], [0, 0]],
            o: [[0, 0], [0, 0], [0, 0], [0, 0]]
        )

        // Create TrackPath with unsorted keyframes
        let pathTrack = TrackPath(
            t: "path",
            v: nil,
            k: [
                KeyframePath(f: 100, v: pathValue3),
                KeyframePath(f: 0, v: pathValue1),
                KeyframePath(f: 50, v: pathValue2)
            ]
        )

        let fill = FillSpec(
            color: TrackColor.constant([1, 0, 0, 1]),
            opacity: nil
        )
        let shapePayload = ShapePayload(path: pathTrack, fill: fill)

        let node = SceneIRNode(
            id: "shape-path-test",
            ty: .shape,
            payload: .shape(shapePayload)
        )

        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 300),
            nodes: [node],
            renderOrder: ["shape-path-test"]
        )

        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // Get keyframes from shape payload
        guard let payload = canonicalized.nodes[0].payload,
              case .shape(let shapePayload) = payload,
              let path = shapePayload.path,
              let keyframes = path.k else {
            XCTFail("Expected shape with path and keyframes")
            return
        }

        // Keyframes should be sorted by frame
        XCTAssertEqual(keyframes.count, 3)
        XCTAssertEqual(keyframes[0].f, 0)
        XCTAssertEqual(keyframes[1].f, 50)
        XCTAssertEqual(keyframes[2].f, 100)
    }
}
