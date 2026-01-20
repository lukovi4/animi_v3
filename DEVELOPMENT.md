# Development Guide

## Prerequisites

- Xcode 15.0+ (macOS 14.0+)
- Swift 5.9+

## Quick Start

### 1. Run Tests

```bash
cd /path/to/animi
swift test
```

Expected output:
```
Executed 150 tests, with 0 failures (0 unexpected)
```

### 2. Build CLI Tool

```bash
swift build
```

Binary location: `.build/debug/tve-tool`

### 3. Run tve-tool

```bash
# Validate Lottie file
.build/debug/tve-tool validate-lottie <path/to/animation.json>

# Compile Lottie → SceneIR
.build/debug/tve-tool compile-lottie <input.json> <output.json>

# Validate Template
.build/debug/tve-tool validate <path/to/template.json>

# Compile Template → SceneIR
.build/debug/tve-tool compile <input.json> <output.json>

# Help
.build/debug/tve-tool help
```

**Example:**
```bash
.build/debug/tve-tool validate-lottie Tests/LottieImportTests/RealInputs/real_4.json
# Output: OK

.build/debug/tve-tool validate-lottie Tests/LottieImportTests/Fixtures/lottie_with_markers.json
# Output: ERROR LOTTIE_UNSUPPORTED: lottie: markers are forbidden
```

### 4. Build & Run DeviceSmokeApp

1. Open `animi.xcodeproj` in Xcode
2. Select **DeviceSmokeApp** target
3. Select device or simulator (iOS 17.0+)
4. Build & Run (⌘R)

**Features:**
- **Lottie Section** — Run Lottie smoke tests from `RealInputs/`
- **Templates Section** — Run Template bundle tests from `RealTemplates/`
- **Inspector** — View SceneIR node tree, properties, resources
- **Preview** — Static canvas rendering with transforms
- **JSON** — Pretty-printed SceneIR output with Copy button

## Project Structure

```
animi/
├── Package.swift                    # Swift Package definition
├── Sources/                         # ~6,600 LOC
│   ├── CoreTypes/                   # ImportError
│   ├── TemplateSpec/                # Template model + validator
│   ├── SceneIR/                     # SceneIR model + validator + canonicalizer
│   ├── LottieImport/                # Lottie model + validator + compiler
│   ├── Importer/                    # Template compiler + user binder
│   ├── TVEToolCore/                 # CLI parser
│   └── tve-tool/                    # CLI entry point
├── Tests/                           # ~3,500 LOC, 150 tests
│   ├── TemplateSpecTests/
│   ├── SceneIRTests/
│   ├── LottieImportTests/
│   │   ├── Fixtures/                # Test fixtures
│   │   └── RealInputs/              # Real Lottie files
│   ├── ImporterTests/
│   │   ├── Fixtures/
│   │   └── RealInputs/              # Template bundles
│   └── TVEToolCoreTests/
├── DeviceSmokeApp/                  # iOS test app (~2,300 LOC)
│   ├── RealTemplates/               # Template bundles for device testing
│   └── ...
├── ONBOARDING.md                    # Full technical documentation (PR#1-24)
└── DEVELOPMENT.md                   # This file
```

## Current State

| Metric | Value |
|--------|-------|
| Git Hash | `4bf31bc` |
| Commit | PR#23-fixup: Global canvasScale at root level |
| Tests | 150 (all passing) |
| Source LOC | ~6,600 |
| Test LOC | ~3,500 |

## Test Execution Details

```bash
$ swift test

Test Suite 'All tests' passed.
Executed 150 tests, with 0 failures (0 unexpected) in 0.07 seconds

Test breakdown:
- TemplateValidatorTests:        16 tests
- TemplateToSceneIRCompilerTests: 23 tests
- SceneIRValidatorTests:         23 tests
- SceneIRCanonicalizerTests:      9 tests
- SceneIRDecodingTests:           4 tests
- LottieImportTests:             37 tests
- RealInputsSmokeTests:           4 tests
- TemplateRealInputsSmokeTests:   8 tests
- SceneIRUserContentBinderTests:  9 tests
- CLIParserTests:                11 tests
- (+ others)
```

## CLI Exit Codes

| Code | Meaning |
|------|---------|
| 0 | Success (prints `OK` for validate, JSON for compile) |
| 1 | Error (prints `ERROR <CATEGORY>: <message>`) |

## Error Categories

| Category | Meaning |
|----------|---------|
| `ANIMATION_INVALID` | Malformed Lottie JSON, missing required fields |
| `LOTTIE_UNSUPPORTED` | Forbidden Lottie features (markers, blend modes, etc.) |
| `TEMPLATE_INVALID` | Invalid template or SceneIR structure |
| `RESOURCE_MISSING` | File not found |
| `RESOURCE_INVALID` | Invalid image format |
| `BINDING_INVALID` | Invalid template binding |
| `COMPILE_FAILED` | General compilation error |
