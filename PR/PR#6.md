# PR#6 Review Document

**Task:** Spec compliance hardening (errors + canonicalization safety)

**Date:** 2026-01-15

**Status:** Ready for review

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | Scope A: compileFailed → bindingInvalid для binding ошибок | ✅ |
| 2 | Scope A: Формат сообщений `binding: ...` | ✅ |
| 3 | Scope A: 2 новых теста + 2 фикстуры | ✅ |
| 4 | Scope B: Тест на сохранение renderOrder | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | selected config not found → `BINDING_INVALID` | ✅ |
| 2 | missing binding for block → `BINDING_INVALID` | ✅ |
| 3 | Сообщения с префиксом `binding:` | ✅ |
| 4 | Тест `testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid` | ✅ |
| 5 | Тест `testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid` | ✅ |
| 6 | Тест `testRenderOrderPreservedEvenIfUnsortedOrRandom` | ✅ |
| 7 | Canonicalizer не меняет non-empty renderOrder | ✅ (уже работало, добавлен explicit тест) |

---

## Non-goals (соблюдены)

| # | Non-goal | Status |
|---|----------|--------|
| 1 | ❌ Не возвращать Mask/TrackMatte | ✅ Не трогали |
| 2 | ❌ Не добавлять новые error categories | ✅ Использовали существующий bindingInvalid |
| 3 | ❌ Не менять CLI команды/опции | ✅ Не меняли |
| 4 | ❌ Не "нормализовать" renderOrder | ✅ Не меняли логику |

---

## Project Structure (Updated)

```
TVEEngine/
├── Sources/
│   └── Importer/
│       └── TemplateToSceneIRCompiler.swift  ← Updated (bindingInvalid)
├── Tests/
│   ├── ImporterTests/
│   │   ├── TemplateToSceneIRCompilerTests.swift  ← Updated (+2 tests)
│   │   └── Fixtures/
│   │       ├── template_missing_selected_config.json  ← NEW
│   │       └── template_missing_binding.json          ← NEW
│   └── SceneIRTests/
│       └── SceneIRCanonicalizerTests.swift  ← Updated (+1 test)
```

---

## Source Code Changes

### Scope A: compileFailed → bindingInvalid

#### Sources/Importer/TemplateToSceneIRCompiler.swift

**Изменение 1: buildAnimationBindings()**

```swift
// Было:
throw ImportError.compileFailed(
    message: "selected animation configuration '\(scene.selectedAnimationConfiguration)' not found in scene '\(scene.sceneId)'"
)

// Стало:
throw ImportError.bindingInvalid(
    message: "binding: selected animation configuration '\(scene.selectedAnimationConfiguration)' not found in scene '\(scene.sceneId)'"
)
```

**Изменение 2: getAnimationId()**

```swift
// Было:
throw ImportError.compileFailed(
    message: "missing animation binding for block '\(blockId)' in selected config '\(scene.selectedAnimationConfiguration)'"
)

// Стало:
throw ImportError.bindingInvalid(
    message: "binding: missing animation binding for block '\(blockId)' in selected config '\(scene.selectedAnimationConfiguration)'"
)
```

---

## New Fixtures

### Tests/ImporterTests/Fixtures/template_missing_selected_config.json

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-missing-selected-config",
  "canvas": { "width": 1080, "height": 1920, "fps": 30 },
  "scenes": [{
    "sceneId": "scene-1",
    "durationFrames": 300,
    "background": { ... },
    "mediaBlocks": [{ "id": "block-1", ... }],
    "animationConfigurations": [
      { "id": "existing-config", "blocks": [{ "blockId": "block-1", "animationId": "anim-1" }] }
    ],
    "selectedAnimationConfiguration": "does-not-exist",
    "resources": { "animations": { "anim-1": "anim-1.json" } }
  }]
}
```

### Tests/ImporterTests/Fixtures/template_missing_binding.json

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-missing-binding",
  "canvas": { "width": 1080, "height": 1920, "fps": 30 },
  "scenes": [{
    "sceneId": "scene-1",
    "durationFrames": 300,
    "background": { ... },
    "mediaBlocks": [
      { "id": "block-1", ... },
      { "id": "block-2", ... }
    ],
    "animationConfigurations": [
      { "id": "partial-config", "blocks": [{ "blockId": "block-1", "animationId": "anim-1" }] }
    ],
    "selectedAnimationConfiguration": "partial-config",
    "resources": { "animations": { "anim-1": "anim-1.json" } }
  }]
}
```

---

## New Tests

### Scope A: ImporterTests

#### testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid

```swift
func testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid() throws {
    let data = try loadFixture("template_missing_selected_config")

    do {
        _ = try TemplateImporter.compileSceneIR(from: data)
        XCTFail("Expected error for missing selected config")
    } catch let error as ImportError {
        XCTAssertEqual(error.category, "BINDING_INVALID")
        XCTAssertTrue(
            error.message.contains("does-not-exist") ||
            error.message.contains("selected") ||
            error.message.contains("configuration")
        )
    }
}
```

#### testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid

```swift
func testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid() throws {
    let data = try loadFixture("template_missing_binding")

    do {
        _ = try TemplateImporter.compileSceneIR(from: data)
        XCTFail("Expected error for missing binding")
    } catch let error as ImportError {
        XCTAssertEqual(error.category, "BINDING_INVALID")
        XCTAssertTrue(
            error.message.contains("block-2") ||
            error.message.contains("missing") ||
            error.message.contains("binding")
        )
    }
}
```

### Scope B: SceneIRCanonicalizerTests

#### testRenderOrderPreservedEvenIfUnsortedOrRandom

```swift
func testRenderOrderPreservedEvenIfUnsortedOrRandom() {
    // PR#6: canonicalizer must NOT change non-empty renderOrder, even if "unsorted"

    let nodeA = SceneIRNode(id: "a", ty: .null)
    let nodeB = SceneIRNode(id: "b", ty: .null)
    let nodeC = SceneIRNode(id: "c", ty: .null)

    // renderOrder is deliberately "random": c, a, b
    let sceneIR = SceneIR(
        version: 1,
        requires: ["core.v1"],
        canvas: SceneIRCanvas(width: 1080, height: 1920, fps: 30, frameCount: 300),
        nodes: [nodeA, nodeB, nodeC],
        renderOrder: ["c", "a", "b"]
    )

    let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

    // renderOrder must NOT change
    XCTAssertEqual(canonicalized.renderOrder, ["c", "a", "b"])

    // But nodes should be sorted by id
    XCTAssertEqual(canonicalized.nodes[0].id, "a")
    XCTAssertEqual(canonicalized.nodes[1].id, "b")
    XCTAssertEqual(canonicalized.nodes[2].id, "c")
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 15:45:45.329.

Test Suite 'CLIParserTests' passed. Executed 11 tests, with 0 failures.

Test Suite 'SceneIRCanonicalizerTests' started.
  testCanonicalizationIsDeterministic passed
  testCanonicalizationProducesSameJsonOutput passed
  testKeyframesSortedByFrame passed
  testNodesSortedById passed
  testRenderOrderGeneratedWhenEmpty passed
  testRenderOrderPreservedEvenIfUnsortedOrRandom passed  ← NEW
  testRenderOrderPreservedWhenNotEmpty passed
  testTrackColorKeyframesSortedByFrame passed
  testTrackPathKeyframesSortedByFrame passed
Test Suite 'SceneIRCanonicalizerTests' passed. Executed 9 tests, with 0 failures.

Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests, with 0 failures.

Test Suite 'TemplateToSceneIRCompilerTests' started.
  testCompileTemplateToSceneIR_Canvas passed
  testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid passed
  testCompileTemplateToSceneIR_ExtAnimIdApplied passed
  testCompileTemplateToSceneIR_ExtContainsSlotAndAnimId passed
  testCompileTemplateToSceneIR_ExtSlotRect passed
  testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid passed  ← NEW
  testCompileTemplateToSceneIR_RenderOrderByZ passed
  testCompileTemplateToSceneIR_SceneNotFound passed
  testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid passed  ← NEW
  testCompileTemplateToSceneIR_TransformFromSlotRect passed
  testCompileTemplateToSceneIR_Valid passed
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 11 tests, with 0 failures.

Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed.
Executed 64 tests, with 0 failures (0 unexpected) in 0.020 seconds.
```

---

## Test Coverage Summary

| Test | What it verifies |
|------|------------------|
| testCompileTemplateToSceneIR_SelectedConfigMissing_ReturnsBindingInvalid | Missing selected config → BINDING_INVALID |
| testCompileTemplateToSceneIR_MissingBinding_ReturnsBindingInvalid | Missing binding for block → BINDING_INVALID |
| testRenderOrderPreservedEvenIfUnsortedOrRandom | Canonicalizer не меняет non-empty renderOrder |

---

## Definition of Done

- [x] `swift build` без warning'ов
- [x] `swift test` — все тесты зелёные
- [x] 2 новых importer fixtures + 2 новых importer tests
- [x] 1 новый canonicalizer test
- [x] Ошибки Stage D: missing config/binding → `BINDING_INVALID`
- [x] Canonicalizer не меняет non-empty renderOrder
- [x] 64 теста всего (16 template + 26 sceneIR + 11 importer + 11 cli)

---

## Note on Error Source

Тесты для binding ошибок проверяют категорию `BINDING_INVALID` независимо от того, приходит ошибка из `TemplateValidator` (который проверяет эти случаи раньше) или из `TemplateToSceneIRCompiler`. Оба возвращают правильную категорию. Главное — контракт API соблюдён.
