# Review Pack for PR#1–PR#17

**Prepared for:** Technical Lead Review
**Date:** 2026-01-18

---

## Quick Start

```bash
# 1. Run all tests
cd TVEEngine && swift test

# 2. Build CLI tool
cd TVEEngine && swift build

# 3. Use CLI tool
.build/debug/tve-tool help
```

**Expected result:** 114 tests pass, build succeeds.

---

## 1. Running Tests

### Swift Package Tests

```bash
cd TVEEngine
swift test
```

**Expected output:**
```
Test Suite 'All tests' passed.
Executed 114 tests, with 0 failures (0 unexpected)
```

### Test Breakdown by Target

| Target | Tests | Description |
|--------|-------|-------------|
| TemplateValidatorTests | 16 | Template JSON validation |
| TemplateToSceneIRCompilerTests | 20 | Template → SceneIR compilation |
| SceneIRValidatorTests | 17 | SceneIR validation rules |
| SceneIRCanonicalizerTests | 9 | Track/node normalization |
| SceneIRDecodingTests | 4 | Masks, mattes decoding |
| LottieImportTests | 31 | Lottie model, validation, compilation |
| RealInputsSmokeTests | 1 | Full pipeline smoke test |
| CLIParserTests | 11 | CLI argument parsing |
| **Total** | **114** | |

### Running Specific Test Target

```bash
swift test --filter LottieImportTests
swift test --filter RealInputsSmokeTests
```

---

## 2. Building tve-tool (CLI)

### Build

```bash
cd TVEEngine
swift build
```

Binary location: `.build/debug/tve-tool`

### Usage

```bash
# Help
.build/debug/tve-tool help

# Validate Lottie file
.build/debug/tve-tool validate-lottie <path/to/animation.json>

# Compile Lottie to SceneIR
.build/debug/tve-tool compile-lottie <input.json> <output.json>

# Validate Template file
.build/debug/tve-tool validate <path/to/template.json>

# Compile Template to SceneIR
.build/debug/tve-tool compile <input.json> <output.json>
```

### Exit Codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | Error (message printed to stderr) |

### Example

```bash
cd TVEEngine
.build/debug/tve-tool compile-lottie Tests/LottieImportTests/RealInputs/minimal_pass.json /tmp/output.json
echo $?  # Should be 0
cat /tmp/output.json  # SceneIR JSON
```

---

## 3. Building & Running DeviceSmokeApp

### Requirements

- Xcode 15+
- iOS 17+ device or simulator
- macOS

### Build Steps

1. Open Xcode project:
   ```bash
   open animi.xcodeproj
   ```

2. Select scheme: **DeviceSmokeApp**

3. Select target device (iOS Simulator or real device)

4. Build & Run: `Cmd+R`

### What DeviceSmokeApp Does

1. **Run Tests** button → executes SmokeRunner on all files in `RealInputs/manifest.json`
2. **Tap on test result** → opens DetailView with:
   - **Inspector tab:** Pipeline stages, node tree, properties, renderOrder
   - **Preview tab:** Canvas with rendered nodes (images, placeholders)
   - **JSON tab:** Pretty-printed SceneIR output

### App Structure

```
DeviceSmokeApp/
├── DeviceSmokeAppApp.swift    # Entry point
├── ContentView.swift          # Test list with NavigationStack
├── DetailView.swift           # Inspector/Preview/JSON tabs
├── PreviewCanvas.swift        # Canvas rendering with transforms
├── Mat3.swift                 # 2D affine transform matrix
├── ImageResolver.swift        # bundle:// URI resolution
└── RealInputs/                # Test files (copied to app bundle)
    ├── manifest.json
    ├── minimal_pass.json
    ├── minimal_pass_with_image.json
    ├── minimal_pass_with_image_rotated.json
    ├── real_4.json
    └── images/
        └── test.png
```

---

## 4. RealInputs & manifest.json

### Location

**For Swift tests:**
```
TVEEngine/Tests/LottieImportTests/RealInputs/
├── manifest.json
├── minimal_pass.json
└── real_4.json
```

**For DeviceSmokeApp:**
```
DeviceSmokeApp/RealInputs/
├── manifest.json
├── minimal_pass.json
├── minimal_pass_with_image.json
├── minimal_pass_with_image_rotated.json
├── real_4.json
└── images/
    └── test.png
```

### manifest.json Format

```json
{
    "inputs": [
        {
            "file": "minimal_pass.json",
            "expect": "PASS",
            "note": "Minimal valid Lottie with single image layer"
        },
        {
            "file": "real_4.json",
            "expect": "PASS",
            "note": "Real Lottie file from After Effects"
        }
    ]
}
```

### Fields

| Field | Type | Description |
|-------|------|-------------|
| `file` | String | Filename (relative to RealInputs/) |
| `expect` | String | `"PASS"` or error category (e.g., `"ANIMATION_INVALID"`) |
| `note` | String? | Optional description |

### How SmokeRunner Uses manifest.json

```
1. Load manifest.json
2. For each entry:
   a. Load file
   b. Decode as LottieAnimation
   c. LottieValidator.validate()
   d. LottieToSceneIRCompiler.compile()
   e. SceneIRValidator.validate()
   f. Compare result with expect:
      - expect="PASS" → must reach success stage
      - expect="ANIMATION_INVALID" → must fail with that category
3. Report pass/fail for each file
```

### Pipeline Stages

| Stage | What happens | Error category on failure |
|-------|--------------|---------------------------|
| `decode` | JSONDecoder.decode(LottieAnimation.self) | DECODE_ERROR |
| `lottie_validate` | LottieValidator.validate() | ANIMATION_INVALID, LOTTIE_UNSUPPORTED |
| `compile` | LottieToSceneIRCompiler.compile() | COMPILE_FAILED, LOTTIE_UNSUPPORTED |
| `sceneir_validate` | SceneIRValidator.validate() | TEMPLATE_INVALID |
| `success` | All stages passed | — |

---

## 5. CI Status

**CI is not configured.**

No `.github/workflows/`, `.gitlab-ci.yml`, or `Jenkinsfile` found.

### Recommended CI Setup (for future)

```yaml
# .github/workflows/test.yml
name: Test
on: [push, pull_request]
jobs:
  test:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: Run tests
        run: |
          cd TVEEngine
          swift test
      - name: Build CLI
        run: |
          cd TVEEngine
          swift build
```

---

## 6. Project Structure Overview

```
animi/
├── animi.xcodeproj/           # Xcode project (DeviceSmokeApp target)
├── TVEEngine/                 # Swift Package
│   ├── Package.swift
│   ├── Sources/
│   │   ├── CoreTypes/         # ImportError enum
│   │   ├── TemplateSpec/      # Template model + validator
│   │   ├── SceneIR/           # SceneIR model + validator + canonicalizer
│   │   ├── LottieImport/      # Lottie model + validator + compiler + SmokeRunner
│   │   ├── Importer/          # TemplateToSceneIRCompiler
│   │   ├── TVEToolCore/       # CLIParser
│   │   └── tve-tool/          # CLI entry point
│   └── Tests/
│       ├── TemplateSpecTests/
│       ├── SceneIRTests/
│       ├── LottieImportTests/
│       │   ├── Fixtures/      # Test JSON files
│       │   └── RealInputs/    # Real Lottie files + manifest
│       ├── ImporterTests/
│       └── TVEToolCoreTests/
├── DeviceSmokeApp/            # iOS app for on-device testing
├── PR/                        # PR documentation (PR#1.md - PR#17.md)
├── ONBOARDING.md              # Technical onboarding document
├── REVIEW.md                  # This file
└── SPEC_MAP.md                # Module → Spec mapping
```

---

## 7. Known Issues / Notes for Reviewer

1. **Template pipeline exists but unused in production** — PR#1-9 built Template→SceneIR, but focus shifted to Lottie in PR#10+

2. **DeviceSmokeApp tests only Lottie** — no Template JSON files in RealInputs

3. **normalizeVec2([x] → [x, x])** — single-value arrays are duplicated (PR#11), may need spec verification

4. **TEMPLATE_INVALID for SceneIR errors** — category name may be confusing, used for SceneIR validation failures

5. **Canonicalizer sorts nodes by id** — may affect renderOrder interpretation

---

## 8. Verification Checklist

```bash
# Step 1: Clone/extract repo
cd animi

# Step 2: Run tests (should be 114 tests, 0 failures)
cd TVEEngine && swift test

# Step 3: Build CLI
swift build

# Step 4: Test CLI
.build/debug/tve-tool validate-lottie Tests/LottieImportTests/RealInputs/minimal_pass.json
# Expected: exit code 0

# Step 5: Open Xcode and run DeviceSmokeApp
open ../animi.xcodeproj
# Select DeviceSmokeApp scheme, run on simulator
# Tap "Run Tests" → should show 4/4 passed
```

**Definition of Done:** All 5 steps complete with expected results.
