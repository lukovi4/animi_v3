# PR#7 Review Document

**Task:** Stage E — Image nodes и resources.images для статичного предпросмотра

**Date:** 2026-01-15

**Status:** Ready for review

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | Image node (img_*) для каждого MediaBlock | ✅ |
| 2 | resources.images с placeholder URI | ✅ |
| 3 | Тест testCompileTemplateToSceneIR_CreatesImageNodesForBlocks | ✅ |
| 4 | Тест testCompileTemplateToSceneIR_ImageResourcesPresent | ✅ |
| 5 | Тест testCompiledSceneIR_PassesValidator | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | img_<blockId> node, ty=image, parent=mb_<blockId> | ✅ |
| 2 | payload.res = "img_<blockId>" | ✅ |
| 3 | tr: p=[0,0], s=[1,1], r=0, o=1, a=nil | ✅ |
| 4 | in/out = 0...frameCount (как у parent) | ✅ |
| 5 | img_* NOT в renderOrder | ✅ |
| 6 | resources.images["img_<blockId>"] | ✅ |
| 7 | uri = "bundle://placeholder.png" | ✅ |
| 8 | w/h = slotRect.w/h as Int (округление вниз) | ✅ |
| 9 | cs="srgb", alpha="straight" | ✅ |
| 10 | SceneIRValidator ловит несостыковки res ↔ resources | ✅ (уже работало) |

---

## Non-goals (соблюдены)

| # | Non-goal | Status |
|---|----------|--------|
| 1 | ❌ Не парсим Lottie/anim json | ✅ Не трогали |
| 2 | ❌ Не создаём shape/precomp из анимаций | ✅ Не делали |
| 3 | ❌ Не делаем masks/mattes | ✅ Не делали |
| 4 | ❌ Не делаем fit/cover/crop математику | ✅ Только базовая структура |

---

## Project Structure (Updated)

```
TVEEngine/
├── Sources/
│   └── Importer/
│       └── TemplateToSceneIRCompiler.swift  ← Updated (+buildImageNode, +buildImageResource)
├── Tests/
│   └── ImporterTests/
│       └── TemplateToSceneIRCompilerTests.swift  ← Updated (+3 tests)
```

---

## Source Code Changes

### Sources/Importer/TemplateToSceneIRCompiler.swift

**Изменение 1: compile() — добавление image nodes и resources**

```swift
// В цикле for block in scene.mediaBlocks:

// PR#7: Add image node as child of mb_* node
let imgNode = buildImageNode(block: block, frameCount: scene.durationFrames)
nodes.append(imgNode)

// PR#7: Add image resource
let imgResource = buildImageResource(block: block)
imageResources["img_\(block.id)"] = imgResource
```

**Изменение 2: buildRenderOrder() — img_* NOT в renderOrder**

```swift
// Note: img_* nodes are NOT in renderOrder - they render as children of mb_*
private static func buildRenderOrder(mediaBlocks: [MediaBlock]) -> [String] {
    // ... returns only "root" and "mb_*" nodes
}
```

**Новая функция: buildImageNode()**

```swift
/// PR#7: Builds image node as child of mb_* container.
private static func buildImageNode(
    block: MediaBlock,
    frameCount: Int
) -> SceneIRNode {
    let nodeId = "img_\(block.id)"
    let parentId = "mb_\(block.id)"
    let resourceId = "img_\(block.id)"

    // Transform: local to parent mb_*, position at origin
    let transform = NodeTransform(
        p: TrackVec2.constant([0, 0]),
        r: TrackFloat.constant(0),
        s: TrackVec2.constant([1, 1]),
        a: nil,
        o: TrackFloat.constant(1)
    )

    return SceneIRNode(
        id: nodeId,
        ty: .image,
        parent: parentId,
        name: nil,
        tr: transform,
        in: 0,
        out: frameCount,
        start: nil,
        payload: .image(ImagePayload(res: resourceId)),
        ext: nil
    )
}
```

**Новая функция: buildImageResource()**

```swift
/// PR#7: Builds image resource for a MediaBlock.
private static func buildImageResource(block: MediaBlock) -> ImageResource {
    // w/h from slotRect, rounded down to int
    let w = Int(block.slotRect.w)
    let h = Int(block.slotRect.h)

    return ImageResource(
        w: w,
        h: h,
        uri: "bundle://placeholder.png",
        cs: "srgb",
        alpha: "straight"
    )
}
```

**Изменение 3: SceneIRResources инициализация**

```swift
// 6. Build resources
let resources = SceneIRResources(
    images: imageResources.isEmpty ? nil : imageResources,
    precomps: nil
)
```

---

## New Tests

### Tests/ImporterTests/TemplateToSceneIRCompilerTests.swift

#### testCompileTemplateToSceneIR_CreatesImageNodesForBlocks

```swift
func testCompileTemplateToSceneIR_CreatesImageNodesForBlocks() throws {
    // PR#7: Each mediaBlock should have a corresponding img_* node
    let data = try loadFixture("template_z_order")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    // Check img_block-high exists with correct parent
    let imgHigh = sceneIR.nodes.first { $0.id == "img_block-high" }
    XCTAssertNotNil(imgHigh, "img_block-high node should exist")
    XCTAssertEqual(imgHigh?.ty, .image)
    XCTAssertEqual(imgHigh?.parent, "mb_block-high")

    // Check img_block-low exists with correct parent
    let imgLow = sceneIR.nodes.first { $0.id == "img_block-low" }
    XCTAssertNotNil(imgLow, "img_block-low node should exist")
    XCTAssertEqual(imgLow?.ty, .image)
    XCTAssertEqual(imgLow?.parent, "mb_block-low")

    // Check image payload res matches resource key
    if case .image(let payload) = imgHigh?.payload {
        XCTAssertEqual(payload.res, "img_block-high")
    } else {
        XCTFail("img_block-high should have image payload")
    }

    if case .image(let payload) = imgLow?.payload {
        XCTAssertEqual(payload.res, "img_block-low")
    } else {
        XCTFail("img_block-low should have image payload")
    }
}
```

#### testCompileTemplateToSceneIR_ImageResourcesPresent

```swift
func testCompileTemplateToSceneIR_ImageResourcesPresent() throws {
    // PR#7: resources.images should contain entry for each block
    let data = try loadFixture("template_z_order")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    // Check resources.images exists
    XCTAssertNotNil(sceneIR.resources)
    XCTAssertNotNil(sceneIR.resources?.images)

    let images = sceneIR.resources?.images

    // Check img_block-high resource
    let imgHighRes = images?["img_block-high"]
    XCTAssertNotNil(imgHighRes, "img_block-high resource should exist")
    XCTAssertEqual(imgHighRes?.w, 100) // slotRect.w from fixture
    XCTAssertEqual(imgHighRes?.h, 100) // slotRect.h from fixture
    XCTAssertEqual(imgHighRes?.uri, "bundle://placeholder.png")
    XCTAssertEqual(imgHighRes?.cs, "srgb")
    XCTAssertEqual(imgHighRes?.alpha, "straight")

    // Check img_block-low resource
    let imgLowRes = images?["img_block-low"]
    XCTAssertNotNil(imgLowRes, "img_block-low resource should exist")
    XCTAssertEqual(imgLowRes?.w, 200) // slotRect.w from fixture
    XCTAssertEqual(imgLowRes?.h, 200) // slotRect.h from fixture
}
```

#### testCompiledSceneIR_PassesValidator

```swift
func testCompiledSceneIR_PassesValidator() throws {
    // PR#7: Compiled SceneIR should pass SceneIRValidator
    let data = try loadFixture("template_z_order")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    // Validate the compiled SceneIR
    let result = SceneIRValidator.validate(sceneIR)
    switch result {
    case .success:
        break // Expected
    case .failure(let error):
        XCTFail("Compiled SceneIR should pass validation: \(error.category): \(error.message)")
    }
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 15:57:55.276.

Test Suite 'CLIParserTests' passed. Executed 11 tests, with 0 failures.

Test Suite 'SceneIRCanonicalizerTests' passed. Executed 9 tests, with 0 failures.

Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests, with 0 failures.

Test Suite 'TemplateToSceneIRCompilerTests' started.
  testCompileTemplateToSceneIR_Canvas passed
  testCompileTemplateToSceneIR_CreatesImageNodesForBlocks passed  ← NEW
  testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid passed
  testCompileTemplateToSceneIR_ExtAnimIdApplied passed
  testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId passed
  testCompileTemplateToSceneIR_ExtSlotRect passed
  testCompileTemplateToSceneIR_ImageResourcesPresent passed  ← NEW
  testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid passed
  testCompileTemplateToSceneIR_RenderOrderByZ passed
  testCompileTemplateToSceneIR_SceneNotFound passed
  testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid passed
  testCompileTemplateToSceneIR_TransformFromSlotRect passed
  testCompileTemplateToSceneIR_Valid passed
  testCompiledSceneIR_PassesValidator passed  ← NEW
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 14 tests, with 0 failures.

Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed.
Executed 67 tests, with 0 failures (0 unexpected) in 0.023 seconds.
```

---

## Test Coverage Summary

| Test | What it verifies |
|------|------------------|
| testCompileTemplateToSceneIR_CreatesImageNodesForBlocks | img_* nodes создаются с правильными id, ty, parent, payload.res |
| testCompileTemplateToSceneIR_ImageResourcesPresent | resources.images содержит записи с правильными w/h/uri/cs/alpha |
| testCompiledSceneIR_PassesValidator | Roundtrip: compile → SceneIRValidator.validate == success |

---

## Node Hierarchy (After PR#7)

```
root (ty=group)
├── mb_block-low (ty=null, z=10)
│   └── img_block-low (ty=image, res="img_block-low")
└── mb_block-high (ty=null, z=20)
    └── img_block-high (ty=image, res="img_block-high")
```

**renderOrder:** `["root", "mb_block-low", "mb_block-high"]`
- img_* НЕ в renderOrder — рендерятся как дети mb_*

---

## Definition of Done

- [x] `swift build` без warning'ов
- [x] `swift test` — все тесты зелёные
- [x] img_* nodes для каждого MediaBlock
- [x] resources.images с placeholder URI
- [x] 3 новых теста (image nodes, resources, validator roundtrip)
- [x] 67 тестов всего (16 template + 26 sceneIR + 14 importer + 11 cli)
- [x] SceneIRValidator ловит несостыковки res ↔ resources.images

---

## CLI Output (After PR#7)

```bash
$ echo '...' | tve compile-template
{
  "version": 1,
  "requires": ["core.v1"],
  "canvas": { "width": 1080, "height": 1920, "fps": 30, "frameCount": 300 },
  "nodes": [
    { "id": "root", "ty": "group", ... },
    { "id": "mb_block-low", "ty": "null", "parent": "root", ... },
    { "id": "img_block-low", "ty": "image", "parent": "mb_block-low", "res": "img_block-low", ... },
    { "id": "mb_block-high", "ty": "null", "parent": "root", ... },
    { "id": "img_block-high", "ty": "image", "parent": "mb_block-high", "res": "img_block-high", ... }
  ],
  "renderOrder": ["root", "mb_block-low", "mb_block-high"],
  "resources": {
    "images": {
      "img_block-low": { "w": 200, "h": 200, "uri": "bundle://placeholder.png", "cs": "srgb", "alpha": "straight" },
      "img_block-high": { "w": 100, "h": 100, "uri": "bundle://placeholder.png", "cs": "srgb", "alpha": "straight" }
    }
  }
}
```
