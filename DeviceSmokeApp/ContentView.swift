//
//  ContentView.swift
//  DeviceSmokeApp
//
//  Created by Evgeny Lukovich on 16/01/2026.
//  Updated PR#16: Inspector + Static Preview
//  Updated PR#21: Templates section
//

import SwiftUI
import LottieImport
import Importer

struct ContentView: View {
    // Lottie results
    @State private var lottieResults: [SmokeRunner.DetailedResult] = []
    // Template results
    @State private var templateResults: [TemplateSmokeRunner.DetailedResult] = []

    @State private var isRunning = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let error = errorMessage {
                    Section("Error") {
                        Text(error)
                            .foregroundColor(.red)
                    }
                }

                if lottieResults.isEmpty && templateResults.isEmpty && !isRunning && errorMessage == nil {
                    Text("Tap 'Run Tests' to start smoke tests")
                        .foregroundColor(.secondary)
                } else if isRunning {
                    HStack {
                        ProgressView()
                        Text("Running tests...")
                    }
                } else {
                    // Section: Lottie
                    if !lottieResults.isEmpty {
                        Section("Lottie (\(lottieResults.filter { $0.testResult.passed }.count)/\(lottieResults.count) passed)") {
                            ForEach(lottieResults, id: \.testResult.file) { result in
                                NavigationLink(destination: DetailView(result: result)) {
                                    LottieResultRow(result: result.testResult)
                                }
                            }
                        }
                    }

                    // Section: Templates (PR#21)
                    if !templateResults.isEmpty {
                        Section("Templates (\(templateResults.filter { $0.testResult.passed }.count)/\(templateResults.count) passed)") {
                            ForEach(templateResults, id: \.testResult.folder) { result in
                                NavigationLink(destination: TemplateDetailView(result: result)) {
                                    TemplateResultRow(result: result.testResult)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Device Smoke Tests")
            .toolbar {
                Button("Run Tests") {
                    runTests()
                }
                .disabled(isRunning)
            }
        }
    }

    private func runTests() {
        isRunning = true
        lottieResults = []
        templateResults = []
        errorMessage = nil

        DispatchQueue.global(qos: .userInitiated).async {
            // Run Lottie tests
            let lottieResults = runLottieTests()

            // Run Template tests
            let templateResults = runTemplateTests()

            DispatchQueue.main.async {
                self.lottieResults = lottieResults
                self.templateResults = templateResults
                self.isRunning = false
            }
        }
    }

    // MARK: - Lottie Tests

    private func runLottieTests() -> [SmokeRunner.DetailedResult] {
        guard let manifestURL = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "RealInputs"),
              let manifestData = try? Data(contentsOf: manifestURL) else {
            DispatchQueue.main.async {
                errorMessage = "RealInputs/manifest.json not found in app bundle."
            }
            return []
        }

        return SmokeRunner.runAllDetailed(manifestData: manifestData) { filename in
            let name = filename.replacingOccurrences(of: ".json", with: "")
            guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "RealInputs") else {
                throw NSError(domain: "DeviceSmokeApp", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "RealInputs/\(filename) not found in app bundle"
                ])
            }
            return try Data(contentsOf: url)
        }
    }

    // MARK: - Template Tests (PR#21)

    private func runTemplateTests() -> [TemplateSmokeRunner.DetailedResult] {
        guard let manifestURL = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "RealTemplates"),
              let manifestData = try? Data(contentsOf: manifestURL) else {
            // RealTemplates is optional, don't show error
            return []
        }

        return TemplateSmokeRunner.runAllDetailed(manifestData: manifestData) { path in
            try loadTemplateFile(path)
        }
    }

    /// PR#21: Load file from template bundle (supports any extension)
    private func loadTemplateFile(_ path: String) throws -> Data {
        let components = path.split(separator: "/").map(String.init)
        guard components.count >= 2 else {
            throw NSError(domain: "DeviceSmokeApp", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid path: \(path)"
            ])
        }

        let fullFilename = components.last!
        let subdirectory = "RealTemplates/" + components.dropLast().joined(separator: "/")

        // Split filename into name and extension
        let (name, ext) = splitFilename(fullFilename)

        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdirectory) else {
            throw NSError(domain: "DeviceSmokeApp", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "File not found: \(path)"
            ])
        }
        return try Data(contentsOf: url)
    }

    private func splitFilename(_ filename: String) -> (name: String, ext: String?) {
        guard let lastDot = filename.lastIndex(of: ".") else {
            return (filename, nil)
        }
        let name = String(filename[..<lastDot])
        let ext = String(filename[filename.index(after: lastDot)...])
        return (name, ext.isEmpty ? nil : ext)
    }
}

// MARK: - Lottie Result Row

struct LottieResultRow: View {
    let result: SmokeRunner.TestResult

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundColor(result.passed ? .green : .red)
                Text(result.file)
                    .font(.headline)
                Spacer()
                Text(result.actual)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(result.actual == "PASS" ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                    .cornerRadius(4)
            }

            HStack {
                Text("Expected: \(result.expected)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Stage: \(result.stage.rawValue)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if let category = result.errorCategory, let message = result.errorMessage {
                Text("\(category): \(message)")
                    .font(.caption2)
                    .foregroundColor(.red)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Template Result Row (PR#21)

struct TemplateResultRow: View {
    let result: TemplateSmokeRunner.TestResult

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: result.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundColor(result.passed ? .green : .red)
                Text(result.folder)
                    .font(.headline)
                Spacer()
                Text(result.actual)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(result.actual == "PASS" ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                    .cornerRadius(4)
            }

            HStack {
                Text("Expected: \(result.expected)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Stage: \(result.stage.rawValue)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if let category = result.errorCategory, let message = result.errorMessage {
                Text("\(category): \(message)")
                    .font(.caption2)
                    .foregroundColor(.red)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    ContentView()
}
