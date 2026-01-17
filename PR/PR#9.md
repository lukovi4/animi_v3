# PR#9 Review Document

**Task:** Stage G — Real preview positioning (anchor + local placement)

**Date:** 2026-01-15

**Status:** Ready for review

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | img_* получает tr.a = [500, 500] (центр placeholder) | ✅ |
| 2 | img_* ext содержит imgW/imgH для отладки | ✅ |
| 3 | Тест testImageAnchorIsCenterOfPlaceholder | ✅ |
| 4 | Тест testImagePositionRemainsZero | ✅ |
| 5 | Тест testImageExtContainsSlotWHAndImgWH | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | tr.a = [imgW/2, imgH/2] = [500, 500] | ✅ |
| 2 | tr.p = [0, 0] остаётся без изменений | ✅ |
| 3 | tr.s = [scale, scale] (формула PR#8) | ✅ Не изменено |
| 4 | tr.r = 0, tr.o = 1 | ✅ Не изменено |
| 5 | mb_* transform не меняем | ✅ Не трогали |
| 6 | img_* ext: slotW/slotH + imgW/imgH | ✅ |
| 7 | scale НЕ в ext | ✅ Только в tr.s |

---

## Non-goals (соблюдены)

| # | Non-goal | Status |
|---|----------|--------|
| 1 | ❌ crop/маски/матты для cover | ✅ Не трогали |
| 2 | ❌ offset-математика по осям | ✅ Не делали |
| 3 | ❌ изменения renderOrder | ✅ Не трогали |
| 4 | ❌ изменения SceneIRValidator/Canonicalizer | ✅ Не трогали |

---

## Project Structure (Updated)

```
TVEEngine/
├── Sources/
│   └── Importer/
│       └── TemplateToSceneIRCompiler.swift  ← Updated (anchor + imgW/H in ext)
├── Tests/
│   └── ImporterTests/
│       └── TemplateToSceneIRCompilerTests.swift  ← Updated (+3 tests)
```

---

## Source Code Changes

### Sources/Importer/TemplateToSceneIRCompiler.swift

**Изменение: buildImageNode() — добавлен anchor и imgW/imgH в ext**

```swift
/// PR#9: Builds image node as child of mb_* container with fit-based scale and centered anchor.
private static func buildImageNode(
    block: MediaBlock,
    frameCount: Int
) -> SceneIRNode {
    let nodeId = "img_\(block.id)"
    let parentId = "mb_\(block.id)"
    let resourceId = "img_\(block.id)"

    // PR#8: Calculate scale based on content.fit
    // Placeholder is 1000x1000, slot dimensions from slotRect
    let imgW: Float = 1000
    let imgH: Float = 1000
    let slotW = block.slotRect.w
    let slotH = block.slotRect.h

    let scale: Float
    switch block.content.fit {
    case .contain:
        scale = min(slotW / imgW, slotH / imgH)
    case .cover:
        scale = max(slotW / imgW, slotH / imgH)
    }

    // PR#9: Transform with centered anchor for proper visual centering
    // anchor = center of placeholder image (500, 500)
    // position = [0,0] in parent mb_* space
    let transform = NodeTransform(
        p: TrackVec2.constant([0, 0]),
        r: TrackFloat.constant(0),
        s: TrackVec2.constant([scale, scale]),
        a: TrackVec2.constant([imgW / 2, imgH / 2]),  // ← NEW: [500, 500]
        o: TrackFloat.constant(1)
    )

    // PR#9: ext with slotW/slotH and imgW/imgH for debugging
    let ext: [String: String] = [
        "slotW": formatFloat(slotW),
        "slotH": formatFloat(slotH),
        "imgW": formatFloat(imgW),   // ← NEW
        "imgH": formatFloat(imgH)    // ← NEW
    ]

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
        ext: ext
    )
}
```

---

## Anchor Centering Logic

### Почему anchor = [500, 500]?

```
Placeholder: 1000 × 1000
Anchor: center = [imgW/2, imgH/2] = [500, 500]

mb_* position: center of slotRect (в Canvas Space)
img_* position: [0, 0] (в Local Space mb_*)
img_* anchor: [500, 500] (в координатах изображения)
```

**Результат:** изображение визуально центрируется относительно mb_* без дополнительной offset-математики.

### Визуализация

```
Canvas Space:
┌─────────────────────────────────────┐
│                                     │
│     ┌─── slotRect ───┐              │
│     │                │              │
│     │   ● mb_*       │  ← center    │
│     │   (p=center)   │              │
│     │                │              │
│     └────────────────┘              │
│                                     │
└─────────────────────────────────────┘

Local Space (mb_*):
       ┌───────────────┐
       │               │
       │   ┌───────┐   │  img_* scaled
       │   │   ●   │   │  by fit
       │   │anchor │   │  p=[0,0]
       │   └───────┘   │  a=[500,500]
       │               │
       └───────────────┘
```

---

## New Tests

### Tests/ImporterTests/TemplateToSceneIRCompilerTests.swift

#### testImageAnchorIsCenterOfPlaceholder

```swift
func testImageAnchorIsCenterOfPlaceholder() throws {
    // PR#9: img_* anchor should be center of placeholder (500, 500) for 1000x1000
    let data = try loadFixture("template_fit_contain")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
    XCTAssertNotNil(imgNode)

    let anchor = imgNode?.tr?.a?.v
    XCTAssertNotNil(anchor)
    XCTAssertEqual(anchor?[0], 500) // imgW / 2 = 1000 / 2
    XCTAssertEqual(anchor?[1], 500) // imgH / 2 = 1000 / 2
}
```

#### testImagePositionRemainsZero

```swift
func testImagePositionRemainsZero() throws {
    // PR#9: img_* position should remain [0, 0] in parent mb_* space
    let data = try loadFixture("template_fit_contain")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
    XCTAssertNotNil(imgNode)

    let position = imgNode?.tr?.p?.v
    XCTAssertNotNil(position)
    XCTAssertEqual(position?[0], 0)
    XCTAssertEqual(position?[1], 0)
}
```

#### testImageExtContainsSlotWHAndImgWH

```swift
func testImageExtContainsSlotWHAndImgWH() throws {
    // PR#9: img_* ext should contain slotW, slotH, imgW, imgH
    let data = try loadFixture("template_fit_contain")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
    XCTAssertNotNil(imgNode)

    let ext = imgNode?.ext
    XCTAssertNotNil(ext)
    XCTAssertEqual(ext?["slotW"], "200")
    XCTAssertEqual(ext?["slotH"], "100")
    XCTAssertEqual(ext?["imgW"], "1000")
    XCTAssertEqual(ext?["imgH"], "1000")
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 18:03:27.131.

Test Suite 'CLIParserTests' passed. Executed 11 tests, with 0 failures.

Test Suite 'SceneIRCanonicalizerTests' passed. Executed 9 tests, with 0 failures.

Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests, with 0 failures.

Test Suite 'TemplateToSceneIRCompilerTests' started.
  testCompiledSceneIR_PassesValidator passed
  testCompileTemplateToSceneIR_Canvas passed
  testCompileTemplateToSceneIR_CreatesImageNodesForBlocks passed
  testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid passed
  testCompileTemplateToSceneIR_ExtAnimIdApplied passed
  testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId passed
  testCompileTemplateToSceneIR_ExtSlotRect passed
  testCompileTemplateToSceneIR_ImageResourcesPresent passed
  testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid passed
  testCompileTemplateToSceneIR_RenderOrderByZ passed
  testCompileTemplateToSceneIR_SceneNotFound passed
  testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid passed
  testCompileTemplateToSceneIR_TransformFromSlotRect passed
  testCompileTemplateToSceneIR_Valid passed
  testImageAnchorIsCenterOfPlaceholder passed  ← NEW
  testImageExtContainsSlotWH passed
  testImageExtContainsSlotWHAndImgWH passed  ← NEW
  testImagePositionRemainsZero passed  ← NEW
  testImageScaleContain_ComputedCorrectly passed
  testImageScaleCover_ComputedCorrectly passed
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 20 tests, with 0 failures.

Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed.
Executed 73 tests, with 0 failures (0 unexpected) in 0.028 seconds.
```

---

## CLI Output (After PR#9)

```bash
$ tve-tool compile-template template.json output.json
OK

$ cat output.json
{
  "nodes": [
    {
      "id": "img_block-1",
      "ty": "image",
      "parent": "mb_block-1",
      "res": "img_block-1",
      "ext": {
        "slotW": "200",
        "slotH": "100",
        "imgW": "1000",
        "imgH": "1000"
      },
      "tr": {
        "p": { "t": "vec2", "v": [0, 0] },
        "r": { "t": "float", "v": 0 },
        "s": { "t": "vec2", "v": [0.1, 0.1] },
        "a": { "t": "vec2", "v": [500, 500] },  // ← NEW
        "o": { "t": "float", "v": 1 }
      },
      ...
    }
  ],
  ...
}
```

---

## Test Coverage Summary

| Test | What it verifies |
|------|------------------|
| testImageAnchorIsCenterOfPlaceholder | tr.a.v == [500, 500] |
| testImagePositionRemainsZero | tr.p.v == [0, 0] |
| testImageExtContainsSlotWHAndImgWH | ext содержит slotW/slotH/imgW/imgH |

---

## Definition of Done

- [x] `swift build` без warning'ов
- [x] `swift test` — все тесты зелёные
- [x] img_* получает tr.a = [500, 500]
- [x] img_* остаётся tr.p = [0, 0]
- [x] img_* ext содержит slotW/slotH/imgW/imgH
- [x] mb_* transform не изменён
- [x] 3 новых теста
- [x] 73 теста всего (16 template + 26 sceneIR + 20 importer + 11 cli)

---

## Node Hierarchy (After PR#9)

```
root (ty=group)
├── mb_block-1 (ty=null, p=[100,50], s=[1,1])
│   └── img_block-1 (ty=image)
│       ├── p=[0,0]        (в Local Space mb_*)
│       ├── a=[500,500]    (центр placeholder)  ← NEW
│       ├── s=[0.1,0.1]    (fit-based scale)
│       └── ext={slotW:200, slotH:100, imgW:1000, imgH:1000}
```

---

## Updated Test Count

| Module | PR#8 | PR#9 | Delta |
|--------|------|------|-------|
| TemplateValidatorTests | 16 | 16 | +0 |
| SceneIRValidatorTests | 17 | 17 | +0 |
| SceneIRCanonicalizerTests | 9 | 9 | +0 |
| TemplateToSceneIRCompilerTests | 17 | 20 | +3 |
| CLIParserTests | 11 | 11 | +0 |
| **Total** | **70** | **73** | **+3** |
