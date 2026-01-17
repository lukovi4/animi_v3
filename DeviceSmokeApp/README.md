# DeviceSmokeApp

iOS app for running smoke tests on real Lottie files through the TVEEngine pipeline.

## How to Run

1. Open `animi.xcodeproj` in Xcode
2. Select scheme **DeviceSmokeApp** (top toolbar)
3. Select a real iOS device (not simulator)
4. Press **Cmd+R** to build and run
5. Tap **"Run Tests"** button in the app

## Expected Results

| File | Expected | Stage |
|------|----------|-------|
| minimal_pass.json | PASS | success |
| real_4.json | FAIL | sceneir_validate |

**Results: 2/2 passed** means both tests behaved as expected per manifest.json.

## Resource Setup

RealInputs folder **must** be added as **Folder Reference** (blue folder icon in Xcode):
- manifest.json
- minimal_pass.json
- real_4.json

If you see error "Could not load manifest.json from RealInputs/" - check that RealInputs is properly added to Copy Bundle Resources as folder reference, not as group.