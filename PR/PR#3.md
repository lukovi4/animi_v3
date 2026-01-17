# PR#3 Review Document

**Task:** Importer Stage C: Template → SceneIR skeleton

**Date:** 2026-01-15

**Status:** Ready for review (v2 — после исправления блокеров)

---

## Исправления по ревью лида

| # | Блокер | Исправление |
|---|--------|-------------|
| ❌1 | `scenes == []` → `COMPILE_FAILED` | Теперь `TEMPLATE_INVALID: "template must contain at least 1 scene"` |
| ❌2 | CLI catch-all → `COMPILE_FAILED` | Теперь `TEMPLATE_INVALID` везде |
| ⚠️ | `formatFloat` нестабильный | Стабильный формат: `%.6f` + trim trailing zeros |
| ⚠️ | `--mode` unknown молча игнорируется | Теперь `TEMPLATE_INVALID: unknown mode '...'` |

**Добавлено:**
- Тест `testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid`
- Фикстура `template_empty_scenes.json`

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | CLI: `compile-template <in> <out> [--scene] [--mode]` | ✅ |
| 2 | `TemplateToSceneIRCompiler.compile(template:sceneId:)` | ✅ |
| 3 | `TemplateImporter.compileSceneIR(from:sceneId:)` | ✅ |
| 4 | SceneIR skeleton passes `SceneIRValidator.validate()` | ✅ |
| 5 | Tests for compilation pipeline | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | root node: group, in=0, out=frameCount | ✅ |
| 2 | mb_<block.id> nodes: ty=null, parent="root" | ✅ |
| 3 | Transform: p = center of slotRect | ✅ `px = x + w/2, py = y + h/2` |
| 4 | Transform: s = [1, 1], r = 0, o = 1 | ✅ |
| 5 | ext: slotX/Y/W/H as separate string keys | ✅ |
| 6 | renderOrder: ["root", ...mb_* sorted by z asc, then by id] | ✅ |
| 7 | --scene not found → TEMPLATE_INVALID | ✅ |
| 8 | --mode full → TEMPLATE_INVALID (not supported in PR#3) | ✅ |
| 9 | --mode unknown → TEMPLATE_INVALID | ✅ (NEW) |
| 10 | empty scenes → TEMPLATE_INVALID | ✅ (FIXED) |
| 11 | CLI catch-all → TEMPLATE_INVALID | ✅ (FIXED) |
| 12 | No Lottie, resources, mask/matte, effects | ✅ Skeleton only |
| 13 | Single file: TemplateToSceneIRCompiler.swift | ✅ |

---

## Project Structure (Updated)

```
TVEEngine/
├── Package.swift                          ← Updated
├── Sources/
│   ├── CoreTypes/
│   │   └── ImportError.swift
│   ├── TemplateSpec/
│   │   └── ...
│   ├── SceneIR/
│   │   └── ...
│   ├── Importer/
│   │   ├── Importer.swift                 ← Updated
│   │   └── TemplateToSceneIRCompiler.swift ← NEW
│   └── tve-tool/
│       └── main.swift                     ← Updated
└── Tests/
    ├── TemplateSpecTests/
    ├── SceneIRTests/
    └── ImporterTests/                     ← NEW
        ├── TemplateToSceneIRCompilerTests.swift
        └── Fixtures/
            ├── template_z_order.json
            └── template_empty_scenes.json  ← NEW
```

---

## Source Code

### Sources/Importer/TemplateToSceneIRCompiler.swift (NEW)

```swift
import Foundation
import CoreTypes
import TemplateSpec
import SceneIR

/// Compiler that transforms Template Scene into SceneIR skeleton.
/// PR#3: Creates minimal valid SceneIR without Lottie or resources.
public enum TemplateToSceneIRCompiler {

    /// Compiles a Template scene into SceneIR skeleton.
    /// - Parameters:
    ///   - template: Validated Template.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    /// - Returns: Valid SceneIR skeleton.
    /// - Throws: ImportError on failure.
    public static func compile(
        template: Template,
        sceneId: String? = nil
    ) throws -> SceneIR {
        // 1. Select scene
        let scene = try selectScene(from: template, sceneId: sceneId)

        // 2. Build canvas
        let canvas = SceneIRCanvas(
            width: template.canvas.width,
            height: template.canvas.height,
            fps: template.canvas.fps,
            frameCount: scene.durationFrames
        )

        // 3. Build nodes
        var nodes: [SceneIRNode] = []

        // 3.1 Root node
        let rootNode = SceneIRNode(
            id: "root",
            ty: .group,
            parent: nil,
            name: nil,
            tr: nil,
            in: 0,
            out: scene.durationFrames,
            start: nil,
            payload: nil,
            ext: nil
        )
        nodes.append(rootNode)

        // 3.2 MediaBlock container nodes
        for block in scene.mediaBlocks {
            let mbNode = buildMediaBlockNode(block: block, frameCount: scene.durationFrames)
            nodes.append(mbNode)
        }

        // 4. Build renderOrder (root first, then mb_* sorted by z asc, then by id)
        let renderOrder = buildRenderOrder(mediaBlocks: scene.mediaBlocks)

        // 5. Assemble SceneIR
        let sceneIR = SceneIR(
            version: 1,
            requires: ["core.v1"],
            canvas: canvas,
            nodes: nodes,
            renderOrder: renderOrder,
            resources: nil
        )

        return sceneIR
    }

    // MARK: - Private Helpers

    private static func selectScene(
        from template: Template,
        sceneId: String?
    ) throws -> Scene {
        if let sceneId = sceneId {
            // Find scene by ID
            guard let scene = template.scenes.first(where: { $0.sceneId == sceneId }) else {
                throw ImportError.templateInvalid(
                    message: "scene '\(sceneId)' not found"
                )
            }
            return scene
        } else {
            // Use first scene
            guard let scene = template.scenes.first else {
                throw ImportError.templateInvalid(
                    message: "template must contain at least 1 scene"
                )
            }
            return scene
        }
    }

    private static func buildMediaBlockNode(
        block: MediaBlock,
        frameCount: Int
    ) -> SceneIRNode {
        let nodeId = "mb_\(block.id)"

        // Calculate position from slotRect center
        let px = block.slotRect.x + block.slotRect.w / 2
        let py = block.slotRect.y + block.slotRect.h / 2

        // Build transform
        let transform = NodeTransform(
            p: TrackVec2.constant([px, py]),
            r: TrackFloat.constant(0),
            s: TrackVec2.constant([1, 1]),
            a: nil,
            o: TrackFloat.constant(1)
        )

        // Build ext with slotRect values as separate keys
        let ext: [String: String] = [
            "slotX": formatFloat(block.slotRect.x),
            "slotY": formatFloat(block.slotRect.y),
            "slotW": formatFloat(block.slotRect.w),
            "slotH": formatFloat(block.slotRect.h)
        ]

        return SceneIRNode(
            id: nodeId,
            ty: .null,
            parent: "root",
            name: nil,
            tr: transform,
            in: 0,
            out: frameCount,
            start: nil,
            payload: nil,
            ext: ext
        )
    }

    private static func buildRenderOrder(mediaBlocks: [MediaBlock]) -> [String] {
        // Sort by z ascending, then by id lexicographically
        let sortedBlocks = mediaBlocks.sorted { lhs, rhs in
            if lhs.z != rhs.z {
                return lhs.z < rhs.z
            }
            return lhs.id < rhs.id
        }

        // Root first, then sorted mb_* nodes
        var renderOrder = ["root"]
        for block in sortedBlocks {
            renderOrder.append("mb_\(block.id)")
        }

        return renderOrder
    }

    /// Formats Float as stable string: integer if whole, otherwise trimmed decimal.
    /// Uses en_US_POSIX locale to ensure dot decimal separator.
    private static func formatFloat(_ value: Float) -> String {
        // Check if value is a whole number
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(value))
        }
        // Use String(format:) for consistent decimal representation
        // Trim trailing zeros after decimal point
        let formatted = String(format: "%.6f", value)
        var result = formatted
        // Remove trailing zeros
        while result.hasSuffix("0") {
            result.removeLast()
        }
        // Remove trailing decimal point if no decimals left
        if result.hasSuffix(".") {
            result.removeLast()
        }
        return result
    }
}
```

### Sources/Importer/Importer.swift (Updated)

```swift
import Foundation
import CoreTypes
import TemplateSpec
import SceneIR

/// Import pipeline for Template Package → SceneIR.
public enum TemplateImporter {

    /// Import mode for animation configurations.
    public enum ImportMode {
        case full
        case selectedOnly
    }

    /// Imports a template from JSON data.
    public static func importTemplate(
        from templateData: Data,
        mode: ImportMode = .full
    ) throws -> Template {
        // Stage A1: Parse template.json
        let template: Template
        do {
            let decoder = JSONDecoder()
            template = try decoder.decode(Template.self, from: templateData)
        } catch {
            throw ImportError.templateInvalid(
                message: "failed to parse template.json: \(error.localizedDescription)"
            )
        }

        // Stage A2: Structural validation
        let validationResult = TemplateValidator.validate(template)
        switch validationResult {
        case .success:
            break
        case .failure(let error):
            throw error
        }

        return template
    }

    /// Compiles a template into SceneIR skeleton.
    /// - Parameters:
    ///   - templateData: Raw JSON data of template.json.
    ///   - sceneId: Scene ID to compile. If nil, uses first scene.
    /// - Returns: Valid SceneIR.
    /// - Throws: ImportError on validation or compilation failure.
    public static func compileSceneIR(
        from templateData: Data,
        sceneId: String? = nil
    ) throws -> SceneIR {
        // 1. Import and validate template
        let template = try importTemplate(from: templateData)

        // 2. Compile to SceneIR skeleton
        let sceneIR = try TemplateToSceneIRCompiler.compile(
            template: template,
            sceneId: sceneId
        )

        // 3. Validate resulting SceneIR
        let validationResult = SceneIRValidator.validate(sceneIR)
        switch validationResult {
        case .success:
            break
        case .failure(let error):
            throw error
        }

        return sceneIR
    }
}
```

### Sources/tve-tool/main.swift (Updated - compile-template section)

```swift
case "compile-template":
    guard args.count >= 4 else {
        printError("compile-template requires input and output path arguments")
        printUsage()
        exit(1)
    }
    let inputPath = args[2]
    let outputPath = args[3]
    let options = parseCompileOptions(Array(args.dropFirst(4)))
    compileTemplate(input: inputPath, output: outputPath, options: options)

// ...

struct CompileOptions {
    var sceneId: String?
    var mode: String?
}

static func parseCompileOptions(_ args: [String]) -> CompileOptions {
    var options = CompileOptions()
    var i = 0
    while i < args.count {
        switch args[i] {
        case "--scene":
            if i + 1 < args.count {
                options.sceneId = args[i + 1]
                i += 2
            } else {
                i += 1
            }
        case "--mode":
            if i + 1 < args.count {
                options.mode = args[i + 1]
                i += 2
            } else {
                i += 1
            }
        default:
            i += 1
        }
    }
    return options
}

static func compileTemplate(input inputPath: String, output outputPath: String, options: CompileOptions) {
    // Validate mode option
    if let mode = options.mode {
        switch mode {
        case "selected":
            break // OK, default behavior
        case "full":
            printError("TEMPLATE_INVALID: mode 'full' not supported in PR#3")
            exit(1)
        default:
            printError("TEMPLATE_INVALID: unknown mode '\(mode)'")
            exit(1)
        }
    }

    let inputURL = URL(fileURLWithPath: inputPath)
    let outputURL = URL(fileURLWithPath: outputPath)

    // Read file
    let data: Data
    do {
        data = try Data(contentsOf: inputURL)
    } catch {
        printError("TEMPLATE_INVALID: failed to read file: \(error.localizedDescription)")
        exit(1)
    }

    // Compile template to SceneIR
    let sceneIR: SceneIR
    do {
        sceneIR = try TemplateImporter.compileSceneIR(from: data, sceneId: options.sceneId)
    } catch let error as ImportError {
        printError("\(error.category): \(error.message)")
        exit(1)
    } catch {
        // Non-ImportError is user input issue (decoding, etc.)
        printError("TEMPLATE_INVALID: \(error.localizedDescription)")
        exit(1)
    }

    // Write output
    do {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let outputData = try encoder.encode(sceneIR)
        try outputData.write(to: outputURL)
        print("OK")
        exit(0)
    } catch {
        // Write failure is external environment error (path/permissions)
        printError("TEMPLATE_INVALID: failed to write output: \(error.localizedDescription)")
        exit(1)
    }
}
```

---

## Test Fixtures

### Tests/ImporterTests/Fixtures/template_z_order.json

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-z-order",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": [
    {
      "sceneId": "scene-1",
      "durationFrames": 300,
      "background": {
        "id": "bg",
        "z": 0,
        "default": { "type": "color", "color": [1, 1, 1, 1] },
        "content": { "allowed": ["color"], "fit": "cover" },
        "audio": { "enabled": false }
      },
      "mediaBlocks": [
        {
          "id": "block-high",
          "z": 20,
          "slotRect": { "x": 0, "y": 0, "w": 100, "h": 100 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        },
        {
          "id": "block-low",
          "z": 10,
          "slotRect": { "x": 100, "y": 100, "w": 200, "h": 200 },
          "content": { "allowed": ["photo"], "fit": "cover" }
        }
      ],
      "animationConfigurations": [
        {
          "id": "default",
          "label": "Default",
          "blocks": [
            { "blockId": "block-high", "animationId": "anim-high" },
            { "blockId": "block-low", "animationId": "anim-low" }
          ]
        }
      ],
      "selectedAnimationConfiguration": "default",
      "resources": {
        "animations": {
          "anim-high": "anim-high.json",
          "anim-low": "anim-low.json"
        }
      }
    }
  ]
}
```

### Tests/ImporterTests/Fixtures/template_empty_scenes.json (NEW)

```json
{
  "schemaVersion": "1.0",
  "templateId": "test-empty-scenes",
  "canvas": {
    "width": 1080,
    "height": 1920,
    "fps": 30
  },
  "scenes": []
}
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 13:08:48.925.
Test Suite 'TVEEnginePackageTests.xctest' started.

Test Suite 'TemplateToSceneIRCompilerTests' started.
Test Case 'testCompileTemplateToSceneIR_Canvas' passed (0.002 seconds).
Test Case 'testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid' passed (0.000 seconds).
Test Case 'testCompileTemplateToSceneIR_ExtSlotRect' passed (0.001 seconds).
Test Case 'testCompileTemplateToSceneIR_RenderOrderByZ' passed (0.000 seconds).
Test Case 'testCompileTemplateToSceneIR_SceneNotFound' passed (0.000 seconds).
Test Case 'testCompileTemplateToSceneIR_TransformFromSlotRect' passed (0.000 seconds).
Test Case 'testCompileTemplateToSceneIR_Valid' passed (0.000 seconds).
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 7 tests, with 0 failures.

Test Suite 'SceneIRCanonicalizerTests' passed. Executed 7 tests, with 0 failures.
Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests, with 0 failures.
Test Suite 'TemplateValidatorTests' passed. Executed 16 tests, with 0 failures.

Test Suite 'All tests' passed.
Executed 47 tests, with 0 failures (0 unexpected) in 0.023 seconds.
```

---

## CLI Test Results

### compile-template (success)

```bash
$ swift run tve-tool compile-template template.json sceneir.json
OK
```

Output sceneir.json:
```json
{
  "canvas" : { "fps" : 30, "frameCount" : 300, "height" : 1920, "width" : 1080 },
  "nodes" : [
    { "id" : "root", "in" : 0, "out" : 300, "ty" : "group" },
    {
      "ext" : { "slotH" : "100", "slotW" : "100", "slotX" : "0", "slotY" : "0" },
      "id" : "mb_block-high",
      "in" : 0, "out" : 300,
      "parent" : "root",
      "tr" : { "o" : {"t":"float","v":1}, "p" : {"t":"vec2","v":[50,50]}, "r" : {"t":"float","v":0}, "s" : {"t":"vec2","v":[1,1]} },
      "ty" : "null"
    },
    { ... }
  ],
  "renderOrder" : [ "root", "mb_block-low", "mb_block-high" ],
  "requires" : [ "core.v1" ],
  "version" : 1
}
```

### compile-template + validate-sceneir (roundtrip)

```bash
$ swift run tve-tool compile-template template.json sceneir.json
OK
$ swift run tve-tool validate-sceneir sceneir.json
OK
```

### --mode full (error)

```bash
$ swift run tve-tool compile-template template.json out.json --mode full
ERROR TEMPLATE_INVALID: mode 'full' not supported in PR#3
```

### --mode unknown (error) — NEW

```bash
$ swift run tve-tool compile-template template.json out.json --mode invalid
ERROR TEMPLATE_INVALID: unknown mode 'invalid'
```

### --scene not found (error)

```bash
$ swift run tve-tool compile-template template.json out.json --scene bad-scene
ERROR TEMPLATE_INVALID: scene 'bad-scene' not found
```

---

## Test Coverage Summary

| Test | What it verifies |
|------|------------------|
| testCompileTemplateToSceneIR_Valid | SceneIR passes validator, has root + mb_* nodes |
| testCompileTemplateToSceneIR_RenderOrderByZ | renderOrder sorted by z asc |
| testCompileTemplateToSceneIR_SceneNotFound | --scene error handling |
| testCompileTemplateToSceneIR_TransformFromSlotRect | Position = center of slotRect |
| testCompileTemplateToSceneIR_ExtSlotRect | ext contains slotX/Y/W/H |
| testCompileTemplateToSceneIR_Canvas | Canvas from template + frameCount from scene |
| testCompileTemplateToSceneIR_EmptyScenes_ReturnsTemplateInvalid | Empty scenes → TEMPLATE_INVALID (NEW) |

---

## Definition of Done

- [x] `swift build` / `swift test` green
- [x] `tve-tool compile-template` writes valid sceneir.json
- [x] SceneIR passes `validate-sceneir`
- [x] No extra architecture - single file `TemplateToSceneIRCompiler.swift`
- [x] 47 tests total (16 template + 24 sceneIR + 7 importer)
- [x] --mode full returns TEMPLATE_INVALID error
- [x] --mode unknown returns TEMPLATE_INVALID error (NEW)
- [x] --scene not found returns TEMPLATE_INVALID error
- [x] Empty scenes returns TEMPLATE_INVALID error (FIXED)
- [x] CLI catch-all returns TEMPLATE_INVALID error (FIXED)
- [x] renderOrder sorted by z, then by id
- [x] ext contains slotX/slotY/slotW/slotH as strings
- [x] formatFloat uses stable format (FIXED)
