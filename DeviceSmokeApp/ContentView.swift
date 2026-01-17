//
//  ContentView.swift
//  DeviceSmokeApp
//
//  Created by Evgeny Lukovich on 16/01/2026.
//  Updated PR#16: Inspector + Static Preview
//

import SwiftUI
import LottieImport

struct ContentView: View {
    @State private var results: [SmokeRunner.DetailedResult] = []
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

                if results.isEmpty && !isRunning && errorMessage == nil {
                    Text("Tap 'Run Tests' to start smoke tests")
                        .foregroundColor(.secondary)
                } else if isRunning {
                    HStack {
                        ProgressView()
                        Text("Running tests...")
                    }
                } else {
                    Section("Results (\(results.filter { $0.testResult.passed }.count)/\(results.count) passed)") {
                        ForEach(results, id: \.testResult.file) { result in
                            NavigationLink(destination: DetailView(result: result)) {
                                ResultRow(result: result.testResult)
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
        results = []
        errorMessage = nil

        DispatchQueue.global(qos: .userInitiated).async {
            // STRICT: RealInputs MUST be a subdirectory in app bundle
            guard let manifestURL = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "RealInputs"),
                  let manifestData = try? Data(contentsOf: manifestURL) else {
                DispatchQueue.main.async {
                    errorMessage = "RealInputs/manifest.json not found in app bundle. Fix: add RealInputs as Folder Reference (blue folder) and ensure it's in Copy Bundle Resources."
                    isRunning = false
                }
                return
            }

            let detailedResults = SmokeRunner.runAllDetailed(manifestData: manifestData) { filename in
                let name = filename.replacingOccurrences(of: ".json", with: "")
                guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "RealInputs") else {
                    throw NSError(domain: "DeviceSmokeApp", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: "RealInputs/\(filename) not found in app bundle"
                    ])
                }
                return try Data(contentsOf: url)
            }

            DispatchQueue.main.async {
                results = detailedResults
                isRunning = false
            }
        }
    }
}

struct ResultRow: View {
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

#Preview {
    ContentView()
}
