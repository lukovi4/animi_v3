// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "TVEEngine",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "CoreTypes", targets: ["CoreTypes"]),
        .library(name: "TemplateSpec", targets: ["TemplateSpec"]),
        .library(name: "SceneIR", targets: ["SceneIR"]),
        .library(name: "LottieImport", targets: ["LottieImport"]),
        .library(name: "Importer", targets: ["Importer"]),
        .executable(name: "tve-tool", targets: ["tve-tool"])
    ],
    targets: [
        // Core Types - shared types, errors, float32 policy
        .target(
            name: "CoreTypes",
            path: "Sources/CoreTypes"
        ),

        // Template Spec - template.json model + validation
        .target(
            name: "TemplateSpec",
            dependencies: ["CoreTypes"],
            path: "Sources/TemplateSpec"
        ),

        // SceneIR - scene IR model (stub for PR#1)
        .target(
            name: "SceneIR",
            dependencies: ["CoreTypes"],
            path: "Sources/SceneIR"
        ),

        // LottieImport - Lottie JSON parsing, validation, compilation to SceneIR
        .target(
            name: "LottieImport",
            dependencies: ["CoreTypes", "SceneIR"],
            path: "Sources/LottieImport"
        ),

        // Importer - import pipeline (stub for PR#1)
        // PR#20: Added LottieImport dependency for TemplateSmokeRunner
        .target(
            name: "Importer",
            dependencies: ["CoreTypes", "TemplateSpec", "SceneIR", "LottieImport"],
            path: "Sources/Importer"
        ),

        // CLI tool internal module (SPM limitation: cannot test executable with @main directly)
        .target(
            name: "TVEToolCore",
            dependencies: ["CoreTypes"],
            path: "Sources/TVEToolCore"
        ),

        // CLI tool
        .executableTarget(
            name: "tve-tool",
            dependencies: ["CoreTypes", "Importer", "SceneIR", "LottieImport", "TVEToolCore"],
            path: "Sources/tve-tool"
        ),

        // Tests
        .testTarget(
            name: "TemplateSpecTests",
            dependencies: ["TemplateSpec", "CoreTypes"],
            path: "Tests/TemplateSpecTests",
            resources: [.copy("Fixtures")]
        ),

        .testTarget(
            name: "SceneIRTests",
            dependencies: ["SceneIR", "CoreTypes"],
            path: "Tests/SceneIRTests",
            resources: [.copy("Fixtures")]
        ),

        .testTarget(
            name: "ImporterTests",
            dependencies: ["Importer", "SceneIR", "TemplateSpec", "CoreTypes", "LottieImport"],
            path: "Tests/ImporterTests",
            resources: [.copy("Fixtures"), .copy("RealInputs")]
        ),

        .testTarget(
            name: "TVEToolTests",
            dependencies: ["TVEToolCore", "CoreTypes"],
            path: "Tests/TVEToolTests"
        ),

        .testTarget(
            name: "LottieImportTests",
            dependencies: ["LottieImport", "SceneIR", "CoreTypes"],
            path: "Tests/LottieImportTests",
            resources: [.copy("Fixtures"), .copy("RealInputs")]
        )
    ]
)
