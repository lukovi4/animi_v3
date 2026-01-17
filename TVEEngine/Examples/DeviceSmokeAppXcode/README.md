# DeviceSmokeApp

iOS app for running smoke tests on real Lottie files through the TVEEngine pipeline.

## Setup

1. Open Xcode and create a new iOS App project in this folder
2. Add TVEEngine package as local dependency (File → Add Package Dependencies → Add Local)
3. Add `RealInputs` folder to Copy Bundle Resources
4. Build and run on iOS 16+ device
5. Tap "Run Tests" to execute smoke tests

## Expected Results

- `minimal_pass.json` → PASS (stage: success)
- `real_4.json` → FAIL (stage: sceneir_validate)
