# PR#8 Review Document

**Task:** Stage F — Минимальный "real preview" layout (fit/cover/contain scale)

**Date:** 2026-01-15

**Status:** Ready for review

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | Placeholder ресурс 1000×1000 (фиксированный) | ✅ |
| 2 | Scale вычисляется по content.fit (cover/contain) | ✅ |
| 3 | img_* ext содержит slotW/slotH для отладки | ✅ |
| 4 | Тест testImageScaleContain_ComputedCorrectly | ✅ |
| 5 | Тест testImageScaleCover_ComputedCorrectly | ✅ |
| 6 | Тест testImageExtContainsSlotWH | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | Placeholder фиксированный 1000×1000 | ✅ buildImageResource() возвращает w=1000, h=1000 |
| 2 | contain: scale = min(slotW/imgW, slotH/imgH) | ✅ |
| 3 | cover: scale = max(slotW/imgW, slotH/imgH) | ✅ |
| 4 | Неизвестный fit → ошибка на этапе декодирования | ✅ FitMode enum, TEMPLATE_INVALID при парсинге |
| 5 | img_* ext содержит slotW/slotH (строки) | ✅ formatFloat() для стабильного формата |
| 6 | Scale НЕ в ext, только в tr.s | ✅ |
| 7 | p остаётся [0,0], r=0, o=1 | ✅ |

---

## Non-goals (соблюдены)

| # | Non-goal | Status |
|---|----------|--------|
| 1 | ❌ Не делаем crop/маски для cover | ✅ Не трогали |
| 2 | ❌ Не трогаем Lottie импорт | ✅ Не трогали |
| 3 | ❌ Не меняем renderOrder | ✅ Не трогали |

---

## Project Structure (Updated)

```
TVEEngine/
├── Sources/
│   └── Importer/
│       └── TemplateToSceneIRCompiler.swift  ← Updated (fit scale + ext slotW/H)
├── Tests/
│   └── ImporterTests/
│       ├── TemplateToSceneIRCompilerTests.swift  ← Updated (+3 tests)
│       └── Fixtures/
│           ├── template_fit_contain.json  ← NEW
│           └── template_fit_cover.json    ← NEW
```

---

## Source Code Changes

### Sources/Importer/TemplateToSceneIRCompiler.swift

**Изменение 1: buildImageResource() — фиксированный размер 1000×1000**

```swift
/// PR#8: Builds image resource for a MediaBlock.
/// Fixed 1000x1000 placeholder size to make fit scaling visible.
private static func buildImageResource(block: MediaBlock) -> ImageResource {
    return ImageResource(
        w: 1000,
        h: 1000,
        uri: "bundle://placeholder.png",
        cs: "srgb",
        alpha: "straight"
    )
}
```

**Изменение 2: buildImageNode() — расчёт scale по fit + ext с slotW/slotH**

```swift
/// PR#8: Builds image node as child of mb_* container with fit-based scale.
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

    // Transform: local to parent mb_*, position at origin, fit-based scale
    let transform = NodeTransform(
        p: TrackVec2.constant([0, 0]),
        r: TrackFloat.constant(0),
        s: TrackVec2.constant([scale, scale]),
        a: nil,
        o: TrackFloat.constant(1)
    )

    // PR#8: ext with slotW/slotH for debugging
    let ext: [String: String] = [
        "slotW": formatFloat(slotW),
        "slotH": formatFloat(slotH)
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

## Scale Calculation Formula

### Contain (вписать, сохранив пропорции)

```
scale = min(slotW / imgW, slotH / imgH)
```

Картинка целиком помещается в слот, могут быть пустые области.

### Cover (заполнить, сохранив пропорции)

```
scale = max(slotW / imgW, slotH / imgH)
```

Картинка полностью покрывает слот, части могут выходить за границы.

### Пример (slot 200×100, placeholder 1000×1000)

| Fit | scaleX | scaleY | Result |
|-----|--------|--------|--------|
| contain | 200/1000=0.2 | 100/1000=0.1 | min → **0.1** |
| cover | 200/1000=0.2 | 100/1000=0.1 | max → **0.2** |

---

## New Test Fixtures

### Tests/ImporterTests/Fixtures/template_fit_contain.json

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-fit-contain",
  "canvas": { "width": 1080, "height": 1920, "fps": 30 },
  "scenes": [{
    "sceneId": "scene-1",
    "durationFrames": 300,
    "background": {
      "id": "bg",
      "z": 0,
      "default": { "type": "color", "color": [1, 1, 1, 1] },
      "content": { "allowed": ["color"], "fit": "cover" },
      "audio": { "enabled": false }
    },
    "mediaBlocks": [{
      "id": "block-1",
      "z": 10,
      "slotRect": { "x": 0, "y": 0, "w": 200, "h": 100 },
      "content": { "allowed": ["photo"], "fit": "contain" }
    }],
    "animationConfigurations": [{
      "id": "default",
      "label": "Default",
      "blocks": [{ "blockId": "block-1", "animationId": "anim-1" }]
    }],
    "selectedAnimationConfiguration": "default",
    "resources": { "animations": { "anim-1": "anim-1.json" } }
  }]
}
```

### Tests/ImporterTests/Fixtures/template_fit_cover.json

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-fit-cover",
  "canvas": { "width": 1080, "height": 1920, "fps": 30 },
  "scenes": [{
    "sceneId": "scene-1",
    "durationFrames": 300,
    "background": {
      "id": "bg",
      "z": 0,
      "default": { "type": "color", "color": [1, 1, 1, 1] },
      "content": { "allowed": ["color"], "fit": "cover" },
      "audio": { "enabled": false }
    },
    "mediaBlocks": [{
      "id": "block-1",
      "z": 10,
      "slotRect": { "x": 0, "y": 0, "w": 200, "h": 100 },
      "content": { "allowed": ["photo"], "fit": "cover" }
    }],
    "animationConfigurations": [{
      "id": "default",
      "label": "Default",
      "blocks": [{ "blockId": "block-1", "animationId": "anim-1" }]
    }],
    "selectedAnimationConfiguration": "default",
    "resources": { "animations": { "anim-1": "anim-1.json" } }
  }]
}
```

---

## New Tests

### Tests/ImporterTests/TemplateToSceneIRCompilerTests.swift

#### testImageScaleContain_ComputedCorrectly

```swift
func testImageScaleContain_ComputedCorrectly() throws {
    // PR#8: contain scale = min(slotW/imgW, slotH/imgH)
    // slot 200x100, placeholder 1000x1000
    // scale = min(200/1000, 100/1000) = min(0.2, 0.1) = 0.1
    let data = try loadFixture("template_fit_contain")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
    XCTAssertNotNil(imgNode)

    let scale = imgNode?.tr?.s?.v
    XCTAssertNotNil(scale)
    XCTAssertEqual(Double(scale?[0] ?? 0), 0.1, accuracy: 0.0001)
    XCTAssertEqual(Double(scale?[1] ?? 0), 0.1, accuracy: 0.0001)
}
```

#### testImageScaleCover_ComputedCorrectly

```swift
func testImageScaleCover_ComputedCorrectly() throws {
    // PR#8: cover scale = max(slotW/imgW, slotH/imgH)
    // slot 200x100, placeholder 1000x1000
    // scale = max(200/1000, 100/1000) = max(0.2, 0.1) = 0.2
    let data = try loadFixture("template_fit_cover")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
    XCTAssertNotNil(imgNode)

    let scale = imgNode?.tr?.s?.v
    XCTAssertNotNil(scale)
    XCTAssertEqual(Double(scale?[0] ?? 0), 0.2, accuracy: 0.0001)
    XCTAssertEqual(Double(scale?[1] ?? 0), 0.2, accuracy: 0.0001)
}
```

#### testImageExtContainsSlotWH

```swift
func testImageExtContainsSlotWH() throws {
    // PR#8: img_* node ext should contain slotW and slotH
    let data = try loadFixture("template_fit_contain")

    let sceneIR = try TemplateImporter.compileSceneIR(from: data)

    let imgNode = sceneIR.nodes.first { $0.id == "img_block-1" }
    XCTAssertNotNil(imgNode)

    let ext = imgNode?.ext
    XCTAssertNotNil(ext)
    XCTAssertEqual(ext?["slotW"], "200")
    XCTAssertEqual(ext?["slotH"], "100")
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 17:27:15.481.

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
  testImageExtContainsSlotWH passed  ← NEW
  testImageScaleContain_ComputedCorrectly passed  ← NEW
  testImageScaleCover_ComputedCorrectly passed  ← NEW
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 17 tests, with 0 failures.

Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed.
Executed 70 tests, with 0 failures (0 unexpected) in 0.032 seconds.
```

---

## CLI Output (After PR#8)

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
        "slotH": "100",
        "slotW": "200"
      },
      "tr": {
        "p": { "t": "vec2", "v": [0, 0] },
        "r": { "t": "float", "v": 0 },
        "s": { "t": "vec2", "v": [0.1, 0.1] },  // ← contain scale
        "o": { "t": "float", "v": 1 }
      },
      ...
    }
  ],
  "resources": {
    "images": {
      "img_block-1": {
        "w": 1000,
        "h": 1000,
        "uri": "bundle://placeholder.png",
        "cs": "srgb",
        "alpha": "straight"
      }
    }
  }
}
```

---

## Test Coverage Summary

| Test | What it verifies |
|------|------------------|
| testImageScaleContain_ComputedCorrectly | contain: scale = min(slotW/imgW, slotH/imgH) = 0.1 |
| testImageScaleCover_ComputedCorrectly | cover: scale = max(slotW/imgW, slotH/imgH) = 0.2 |
| testImageExtContainsSlotWH | img_* ext содержит slotW/slotH как строки |

---

## Definition of Done

- [x] `swift build` без warning'ов
- [x] `swift test` — все тесты зелёные
- [x] Placeholder 1000×1000 (фиксированный)
- [x] Scale вычисляется по content.fit (cover/contain)
- [x] img_* ext содержит slotW/slotH
- [x] 2 новые фикстуры (template_fit_contain, template_fit_cover)
- [x] 3 новых теста
- [x] 70 тестов всего (16 template + 26 sceneIR + 17 importer + 11 cli)

---

## Node Hierarchy (After PR#8)

```
root (ty=group)
├── mb_block-1 (ty=null, p=[100,50])
│   └── img_block-1 (ty=image, p=[0,0], s=[0.1,0.1], ext={slotW:200, slotH:100})
```

**Логика:**
- mb_* позиционирует слот в Canvas Space (центр слота)
- img_* масштабирует картинку по fit в Local Space родителя
- slotW/slotH в ext для отладки layout

---

## Updated Test Count

| Module | PR#7 | PR#8 | Delta |
|--------|------|------|-------|
| TemplateValidatorTests | 16 | 16 | +0 |
| SceneIRValidatorTests | 17 | 17 | +0 |
| SceneIRCanonicalizerTests | 9 | 9 | +0 |
| TemplateToSceneIRCompilerTests | 14 | 17 | +3 |
| CLIParserTests | 11 | 11 | +0 |
| **Total** | **67** | **70** | **+3** |
