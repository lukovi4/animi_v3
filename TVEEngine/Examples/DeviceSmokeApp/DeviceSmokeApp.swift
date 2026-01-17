import SwiftUI
import LottieImport

@main
struct DeviceSmokeApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var results: [SmokeRunner.TestResult] = []
    @State private var isRunning = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationView {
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
                    Section("Results (\(results.filter { $0.passed }.count)/\(results.count) passed)") {
                        ForEach(results, id: \.file) { result in
                            ResultRow(result: result)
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
            // Load manifest from app bundle
            guard let manifestURL = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "RealInputs"),
                  let manifestData = try? Data(contentsOf: manifestURL) else {
                DispatchQueue.main.async {
                    errorMessage = "Could not load manifest.json from RealInputs/"
                    isRunning = false
                }
                return
            }

            // Run tests using SmokeRunner
            let testResults = SmokeRunner.runAll(manifestData: manifestData) { filename in
                guard let url = Bundle.main.url(
                    forResource: filename.replacingOccurrences(of: ".json", with: ""),
                    withExtension: "json",
                    subdirectory: "RealInputs"
                ) else {
                    throw NSError(domain: "DeviceSmokeApp", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: "File not found: \(filename)"
                    ])
                }
                return try Data(contentsOf: url)
            }

            DispatchQueue.main.async {
                results = testResults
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
