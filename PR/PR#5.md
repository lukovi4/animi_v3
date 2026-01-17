# PR#5 Review Document

**Task:** Cleanup & CLI Strict Options Parsing + SceneIR model hygiene

**Date:** 2026-01-15

**Status:** Ready for review (v2 — исправлено по замечаниям)

---

## Исправления по ревью лида

| Замечание | Исправление |
|-----------|-------------|
| TVEToolLib → TVEToolCore | ✅ Переименовано |
| Попробовать Вариант A | ✅ Попробовано, SPM блокирует |
| Комментарий про SPM limitation | ✅ Добавлен |

**Ошибка SPM при Варианте A:**
```
error: 'main' attribute cannot be used in a module that contains top-level code
```

SPM не позволяет тестировать executable targets с `@main` напрямую. Реализован Вариант B.

---

## Deliverables

| # | Deliverable | Status |
|---|-------------|--------|
| 1 | Part A: CLI strict parsing для compile-template | ✅ |
| 2 | Part A: TVEToolCore модуль (SPM limitation workaround) | ✅ |
| 3 | Part A: 11 unit тестов для CLIParser | ✅ |
| 4 | Part B: Удалены Mask/TrackMatte из SceneIR | ✅ |

---

## Tech Lead Requirements Compliance

| # | Requirement | Implementation |
|---|-------------|----------------|
| 1 | `--scene` без значения → `TEMPLATE_INVALID: --scene requires a value` | ✅ |
| 2 | `--mode` без значения → `TEMPLATE_INVALID: --mode requires a value` | ✅ |
| 3 | Неизвестный флаг → `TEMPLATE_INVALID: unknown option '--whatever'` | ✅ |
| 4 | `--mode full` → сохранить существующее сообщение | ✅ |
| 5 | `--mode <unknown>` → `TEMPLATE_INVALID: unknown mode '<value>'` | ✅ |
| 6 | 5+ unit тестов для парсера (без запуска процесса) | ✅ (11 тестов) |
| 7 | Удалить Mask, MaskOperation, TrackMatte, MatteMode | ✅ |

---

## Project Structure (Updated)

```
TVEEngine/
├── Sources/
│   ├── TVEToolCore/                        ← SPM workaround module
│   │   └── CLIParser.swift                 ← NEW
│   ├── tve-tool/
│   │   └── main.swift                      ← Updated (uses TVEToolCore)
│   └── SceneIR/
│       └── SceneIR.swift                   ← Updated (removed Mask/TrackMatte)
├── Tests/
│   └── TVEToolTests/                       ← NEW
│       └── CLIParserTests.swift            ← NEW (11 tests)
└── Package.swift                           ← Updated
```

---

## Source Code Changes

### Part A: CLI Strict Parsing

#### Sources/TVEToolCore/CLIParser.swift (NEW)

```swift
// TVEToolCore - internal module for tve-tool CLI parsing.
// SPM limitation: cannot test executable targets with @main attribute directly.
// Error: "'main' attribute cannot be used in a module that contains top-level code"
// Otherwise this code would live in Sources/tve-tool/.

import Foundation
import CoreTypes

/// Options for compile-template command.
/// Note: public for access from tve-tool executable, not exported as library API.
public struct CompileOptions: Equatable {
    public var sceneId: String?
    public var mode: String?

    public init(sceneId: String? = nil, mode: String? = nil) {
        self.sceneId = sceneId
        self.mode = mode
    }
}

/// CLI argument parser for tve-tool.
/// Note: public for access from tve-tool executable, not exported as library API.
public enum CLIParser {

    /// Parses compile-template options from command line arguments.
    public static func parseCompileOptions(_ args: [String]) throws -> CompileOptions {
        var options = CompileOptions()
        var i = 0

        while i < args.count {
            let arg = args[i]

            guard arg.hasPrefix("--") else {
                throw ImportError.templateInvalid(
                    message: "unknown option '\(arg)'"
                )
            }

            switch arg {
            case "--scene":
                guard i + 1 < args.count else {
                    throw ImportError.templateInvalid(
                        message: "--scene requires a value"
                    )
                }
                let value = args[i + 1]
                if value.hasPrefix("--") {
                    throw ImportError.templateInvalid(
                        message: "--scene requires a value"
                    )
                }
                options.sceneId = value
                i += 2

            case "--mode":
                guard i + 1 < args.count else {
                    throw ImportError.templateInvalid(
                        message: "--mode requires a value"
                    )
                }
                let value = args[i + 1]
                if value.hasPrefix("--") {
                    throw ImportError.templateInvalid(
                        message: "--mode requires a value"
                    )
                }
                switch value {
                case "selected":
                    options.mode = value
                case "full":
                    throw ImportError.templateInvalid(
                        message: "mode 'full' not supported in PR#3"
                    )
                default:
                    throw ImportError.templateInvalid(
                        message: "unknown mode '\(value)'"
                    )
                }
                i += 2

            default:
                throw ImportError.templateInvalid(
                    message: "unknown option '\(arg)'"
                )
            }
        }

        return options
    }
}
```

#### Sources/tve-tool/main.swift (Updated)

```swift
import TVEToolCore

// В case "compile-template":
do {
    let options = try CLIParser.parseCompileOptions(Array(args.dropFirst(4)))
    compileTemplate(input: inputPath, output: outputPath, options: options)
} catch let error as ImportError {
    printError("\(error.category): \(error.message)")
    exit(1)
}
```

---

### Part B: SceneIR Model Hygiene

#### Sources/SceneIR/SceneIR.swift (Updated)

**Удалены неиспользуемые структуры:**
- `Mask` struct
- `MaskOperation` enum
- `TrackMatte` struct
- `MatteMode` enum

---

## Package.swift Changes

```swift
// SPM workaround: cannot test executable with @main directly
.target(
    name: "TVEToolCore",
    dependencies: ["CoreTypes"],
    path: "Sources/TVEToolCore"
),

.executableTarget(
    name: "tve-tool",
    dependencies: ["CoreTypes", "Importer", "SceneIR", "TVEToolCore"],
    path: "Sources/tve-tool"
),

.testTarget(
    name: "TVEToolTests",
    dependencies: ["TVEToolCore", "CoreTypes"],
    path: "Tests/TVEToolTests"
)
```

---

## Test Results

```
Test Suite 'All tests' started at 2026-01-15 15:10:24.788.

Test Suite 'CLIParserTests' started.
  testParseOptions_BothOptions_OK passed
  testParseOptions_EmptyArgs_OK passed
  testParseOptions_ModeFull_ReturnsTemplateInvalid passed
  testParseOptions_ModeSelected_OK passed
  testParseOptions_ModeUnknown_ReturnsTemplateInvalid passed
  testParseOptions_ModeWithoutValue_ReturnsTemplateInvalid passed
  testParseOptions_PositionalArgument_ReturnsTemplateInvalid passed
  testParseOptions_SceneFollowedByFlag_ReturnsTemplateInvalid passed
  testParseOptions_SceneWithoutValue_ReturnsTemplateInvalid passed
  testParseOptions_SceneWithValue_OK passed
  testParseOptions_UnknownOption_ReturnsTemplateInvalid passed
Test Suite 'CLIParserTests' passed. Executed 11 tests, with 0 failures.

Test Suite 'SceneIRCanonicalizerTests' passed. Executed 8 tests.
Test Suite 'SceneIRValidatorTests' passed. Executed 17 tests.
Test Suite 'TemplateToSceneIRCompilerTests' passed. Executed 9 tests.
Test Suite 'TemplateValidatorTests' passed. Executed 16 tests.

Test Suite 'All tests' passed.
Executed 61 tests, with 0 failures (0 unexpected) in 0.021 seconds.
```

---

## CLI Manual Verification

```bash
$ tve-tool compile-template x.json out.json --scene
ERROR TEMPLATE_INVALID: --scene requires a value

$ tve-tool compile-template x.json out.json --mode
ERROR TEMPLATE_INVALID: --mode requires a value

$ tve-tool compile-template x.json out.json --unknown
ERROR TEMPLATE_INVALID: unknown option '--unknown'

$ tve-tool compile-template x.json out.json --mode full
ERROR TEMPLATE_INVALID: mode 'full' not supported in PR#3

$ tve-tool compile-template x.json out.json --mode garbage
ERROR TEMPLATE_INVALID: unknown mode 'garbage'
```

---

## Definition of Done

- [x] `swift build` / `swift test` green
- [x] CLI strict parsing: все невалидные аргументы → `TEMPLATE_INVALID`
- [x] TVEToolCore модуль (SPM workaround, не TVEToolLib)
- [x] Комментарий про SPM limitation в коде
- [x] 11 unit тестов для CLIParser
- [x] Mask/TrackMatte/MaskOperation/MatteMode удалены из SceneIR
- [x] 61 тест всего (16 template + 25 sceneIR + 9 importer + 11 cli)
