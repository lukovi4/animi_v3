# PR#4 Review Document

**Task:** Importer Stage D: Apply Selected Animation Config + Spec alignment (Shape path)

**Date:** 2026-01-15

**Status:** Ready for review

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | Part A: animId в ext каждой mb_* ноды | ✅ |
| 2 | Part B: ShapePayload.path → TrackPath | ✅ |
| 3 | Canonicalizer применяет canonicalizeTrackPath к shape.path | ✅ |
| 4 | Фикстуры обновлены на TrackPath формат | ✅ |
| 5 | Новые тесты для PR#4 | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | ext содержит animId из selectedAnimationConfiguration | ✅ |
| 2 | animId берётся из scene.animationConfigurations[].blocks[] | ✅ |
| 3 | Missing config → compileFailed | ✅ |
| 4 | Missing binding → compileFailed | ✅ |
| 5 | ShapePayload.path: TrackPath? (не PathValue?) | ✅ |
| 6 | SceneIRNode парсит path как TrackPath | ✅ |
| 7 | Canonicalizer сортирует keyframes в path | ✅ |
| 8 | Фикстуры valid_shape.json обновлены | ✅ |

---

## Project Structure (Updated)

```
TVEEngine/
├── Sources/
│   ├── Importer/
│   │   └── TemplateToSceneIRCompiler.swift  ← Updated (animId)
│   └── SceneIR/
│       ├── SceneIR.swift                    ← Updated (TrackPath)
│       └── SceneIRCanonicalizer.swift       ← Updated (canonicalize path)
└── Tests/
    ├── ImporterTests/
    │   └── TemplateToSceneIRCompilerTests.swift  ← Updated (+2 tests)
    └── SceneIRTests/
        ├── SceneIRCanonicalizerTests.swift       ← Updated (+1 test)
        └── Fixtures/
            ├── valid_shape.json                  ← Updated (TrackPath format)
            └── invalid_shape_missing_fill.json   ← Updated (TrackPath format)
```

---

## Source Code Changes

### Part A: animId в ext

#### Sources/Importer/TemplateToSceneIRCompiler.swift

**Новые функции:**

```swift
/// Builds animation bindings map [blockId: animationId] from selected config.
private static func buildAnimationBindings(for scene: Scene) throws -> [String: String] {
    // Find selected config
    guard let config = scene.animationConfigurations.first(where: {
        $0.id == scene.selectedAnimationConfiguration
    }) else {
        throw ImportError.compileFailed(
            message: "selected animation configuration '\(scene.selectedAnimationConfiguration)' not found in scene '\(scene.sceneId)'"
        )
    }

    // Build blockId -> animationId map
    var bindings: [String: String] = [:]
    for binding in config.blocks {
        bindings[binding.blockId] = binding.animationId
    }
    return bindings
}

/// Gets animation ID for a block from bindings map.
private static func getAnimationId(
    for blockId: String,
    bindings: [String: String],
    scene: Scene
) throws -> String {
    guard let animId = bindings[blockId] else {
        throw ImportError.compileFailed(
            message: "missing animation binding for block '\(blockId)' in selected config '\(scene.selectedAnimationConfiguration)'"
        )
    }
    return animId
}
```

**Изменения в compile():**

```swift
public static func compile(
    template: Template,
    sceneId: String? = nil
) throws -> SceneIR {
    // 1. Select scene
    let scene = try selectScene(from: template, sceneId: sceneId)

    // 2. Build animation bindings map from selected config  ← NEW
    let animBindings = try buildAnimationBindings(for: scene)

    // ...

    // 4.2 MediaBlock container nodes
    for block in scene.mediaBlocks {
        let animId = try getAnimationId(for: block.id, bindings: animBindings, scene: scene)  // ← NEW
        let mbNode = buildMediaBlockNode(block: block, animId: animId, frameCount: scene.durationFrames)
        nodes.append(mbNode)
    }
    // ...
}
```

**Изменения в buildMediaBlockNode():**

```swift
private static func buildMediaBlockNode(
    block: MediaBlock,
    animId: String,  // ← NEW parameter
    frameCount: Int
) -> SceneIRNode {
    // ...

    // Build ext with slotRect values and animId
    let ext: [String: String] = [
        "slotX": formatFloat(block.slotRect.x),
        "slotY": formatFloat(block.slotRect.y),
        "slotW": formatFloat(block.slotRect.w),
        "slotH": formatFloat(block.slotRect.h),
        "animId": animId  // ← NEW
    ]

    // ...
}
```

---

### Part B: ShapePayload.path → TrackPath

#### Sources/SceneIR/SceneIR.swift

**ShapePayload изменён:**

```swift
/// Shape node payload (fill-only in v1).
/// path and fill are optional for parsing, but validator requires them.
/// PR#4: path is TrackPath (can be animated), not just PathValue.
public struct ShapePayload: Codable, Equatable {
    public let path: TrackPath?  // ← Changed from PathValue?
    public let fill: FillSpec?

    public init(path: TrackPath?, fill: FillSpec?) {
        self.path = path
        self.fill = fill
    }
}
```

**SceneIRNode.init(from:) парсинг shape:**

```swift
case .shape:
    let path = try container.decodeIfPresent(TrackPath.self, forKey: .path)  // ← Changed
    let fill = try container.decodeIfPresent(FillSpec.self, forKey: .fill)
    if path != nil || fill != nil {
        payload = .shape(ShapePayload(path: path, fill: fill))
    } else {
        payload = nil
    }
```

#### Sources/SceneIR/SceneIRCanonicalizer.swift

**canonicalizePayload обновлён:**

```swift
case .shape(let shapePayload):
    // Canonicalize path (TrackPath), fill.color (TrackColor) and fill.opacity (TrackFloat)
    let canonicalizedPath = shapePayload.path.map { canonicalizeTrackPath($0) }  // ← NEW
    let canonicalizedFill = shapePayload.fill.map { canonicalizeFillSpec($0) }
    return .shape(ShapePayload(path: canonicalizedPath, fill: canonicalizedFill))
```

---

## Updated Fixtures

### Tests/SceneIRTests/Fixtures/valid_shape.json

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "shape-1",
      "ty": "shape",
      "path": {
        "t": "path",
        "v": {
          "c": true,
          "p": [[0, 0], [100, 0], [100, 100], [0, 100]],
          "i": [[0, 0], [0, 0], [0, 0], [0, 0]],
          "o": [[0, 0], [0, 0], [0, 0], [0, 0]]
        }
      },
      "fill": {
        "color": { "t": "color", "v": [1, 0, 0, 1] }
      }
    }
  ],
  "renderOrder": ["shape-1"]
}
```

### Tests/SceneIRTests/Fixtures/invalid_shape_missing_fill.json

```json
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30,
    "frameCount": 300
  },
  "nodes": [
    {
      "id": "shape-1",
      "ty": "shape",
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
  ],
  "renderOrder": []
}
```

---

## New Tests

### ImporterTests

#### testCompileTemplateToSceneIR_ExtAnimIdApplied

```swift
func testCompileTemplateToSceneIR_ExtAnimIdApplied() throws {
    // PR#4: animId should be added to ext from selected animation configuration
    let data = try loadFixture("template_z_order")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    // Find mb_block-low node - should have animId = "anim-low"
    let blockLowNode = sceneIR.nodes.first { $0.id == "mb_block-low" }
    XCTAssertNotNil(blockLowNode)
    XCTAssertEqual(blockLowNode?.ext?["animId"], "anim-low")

    // Find mb_block-high node - should have animId = "anim-high"
    let blockHighNode = sceneIR.nodes.first { $0.id == "mb_block-high" }
    XCTAssertNotNil(blockHighNode)
    XCTAssertEqual(blockHighNode?.ext?["animId"], "anim-high")
}
```

#### testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId

```swift
func testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId() throws {
    // PR#4: ext should contain both slotX/Y/W/H and animId
    let data = try loadFixture("template_z_order")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    // Find mb_block-low node (slotRect: x=100, y=100, w=200, h=200, animId: anim-low)
    let blockLowNode = sceneIR.nodes.first { $0.id == "mb_block-low" }
    XCTAssertNotNil(blockLowNode)

    let ext = blockLowNode?.ext
    XCTAssertNotNil(ext)

    // Should have all 5 keys
    XCTAssertEqual(ext?["slotX"], "100")
    XCTAssertEqual(ext?["slotY"], "100")
    XCTAssertEqual(ext?["slotW"], "200")
    XCTAssertEqual(ext?["slotH"], "200")
    XCTAssertEqual(ext?["animId"], "anim-low")
}
```

### SceneIRTests

#### testTrackPathKeyframesSortedByFrame

```swift
func testTrackPathKeyframesSortedByFrame() {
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

    // ... create shape node with pathTrack ...

    let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

    // Keyframes should be sorted by frame
    XCTAssertEqual(keyframes[0].f, 0)
    XCTAssertEqual(keyframes[1].f, 50)
    XCTAssertEqual(keyframes[2].f, 100)
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 14:05:55.479.
Test Suite 'TVEEnginePackageTests.xctest' started.

Test Suite 'SceneIRCanonicalizerTests' started.
  testCanonicalizationIsDeterministic passed
  testCanonicalizationProducesSameJsonOutput passed
  testKeyframesSortedByFrame passed
  testNodesSortedById passed
  testRenderOrderGeneratedWhenEmpty passed
  testRenderOrderPreservedWhenNotEmpty passed
  testTrackColorKeyframesSortedByFrame passed
  testTrackPathKeyframesSortedByFrame passed  ← NEW
Test Suite 'SceneIRCanonicalizerTests' passed. Executed 8 tests, with 0 failures.

Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests, with 0 failures.

Test Suite 'TemplateToSceneIRCompilerTests' started.
  testCompileTemplateToSceneIR_Canvas passed
  testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid passed
  testCompileTemplateToSceneIR_ExtAnimIdApplied passed  ← NEW
  testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId passed  ← NEW
  testCompileTemplateToSceneIR_ExtSlotRect passed
  testCompileTemplateToSceneIR_RenderOrderByZ passed
  testCompileTemplateToSceneIR_SceneNotFound passed
  testCompileTemplateToSceneIR_TransformFromSlotRect passed
  testCompileTemplateToSceneIR_Valid passed
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 9 tests, with 0 failures.

Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed.
Executed 50 tests, with 0 failures (0 unexpected) in 0.025 seconds.
```

---

## CLI Test Results

### compile-template (with animId)

```bash
$ swift run tve-tool compile-template template.json sceneir.json
OK
```

Output sceneir.json (фрагмент):

```json
{
  "nodes": [
    {
      "id": "root",
      "ty": "group",
      "in": 0,
      "out": 300
    },
    {
      "id": "mb_block-high",
      "ty": "null",
      "parent": "root",
      "ext": {
        "animId": "anim-high",
        "slotH": "100",
        "slotW": "100",
        "slotX": "0",
        "slotY": "0"
      },
      "tr": { ... }
    },
    {
      "id": "mb_block-low",
      "ty": "null",
      "parent": "root",
      "ext": {
        "animId": "anim-low",
        "slotH": "200",
        "slotW": "200",
        "slotX": "100",
        "slotY": "100"
      },
      "tr": { ... }
    }
  ],
  "renderOrder": ["root", "mb_block-low", "mb_block-high"]
}
```

### validate-sceneir (roundtrip)

```bash
$ swift run tve-tool compile-template template.json sceneir.json
OK
$ swift run tve-tool validate-sceneir sceneir.json
OK
```

---

## Test Coverage Summary

| Test | What it verifies |
|------|------------------|
| testCompileTemplateToSceneIR_ExtAnimIdApplied | animId правильно извлекается из selectedConfig |
| testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId | ext содержит все 5 ключей (slot + animId) |
| testTrackPathKeyframesSortedByFrame | Canonicalizer сортирует keyframes в TrackPath |
| testValidShape | Shape с TrackPath парсится корректно |
| testShapeMissingFill | Shape без fill возвращает ошибку |
| testTrackColorKeyframesSortedByFrame | Updated: использует TrackPath вместо PathValue |

---

## Definition of Done

- [x] `swift build` / `swift test` green
- [x] compile-template output включает animId в ext каждой mb_* ноды
- [x] SceneIR shape.path соответствует спеке (TrackPath)
- [x] Canonicalizer сортирует keyframes в path
- [x] Фикстуры обновлены на TrackPath формат
- [x] 50 тестов всего (16 template + 25 sceneIR + 9 importer)
- [x] +3 новых теста для PR#4
- [x] Defensive guards: compileFailed для missing config/binding

---

## Backlog → PR#5

| # | Item | Notes |
|---|------|-------|
| 1 | Mask/TrackMatte структуры не используются | Либо удалить, либо подключить к SceneIRNode + валидация/canonicalization |
| 2 | CLI option parsing: --scene/--mode без значения | Сейчас проглатывается, нужна явная ошибка |
