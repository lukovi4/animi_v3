import Foundation
import CoreTypes
import Importer
import SceneIR

/// CLI entry point for tve-tool.
@main
struct TVETool {
    static func main() {
        let args = CommandLine.arguments

        guard args.count >= 2 else {
            printUsage()
            exit(1)
        }

        let command = args[1]

        switch command {
        case "validate-template":
            guard args.count >= 3 else {
                printError("validate-template requires a path argument")
                printUsage()
                exit(1)
            }
            let path = args[2]
            validateTemplate(at: path)

        case "validate-sceneir":
            guard args.count >= 3 else {
                printError("validate-sceneir requires a path argument")
                printUsage()
                exit(1)
            }
            let path = args[2]
            validateSceneIR(at: path)

        case "canonicalize-sceneir":
            guard args.count >= 4 else {
                printError("canonicalize-sceneir requires input and output path arguments")
                printUsage()
                exit(1)
            }
            let inputPath = args[2]
            let outputPath = args[3]
            canonicalizeSceneIR(input: inputPath, output: outputPath)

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

        case "help", "--help", "-h":
            printUsage()
            exit(0)

        default:
            printError("unknown command: \(command)")
            printUsage()
            exit(1)
        }
    }

    // MARK: - Template Commands

    static func validateTemplate(at path: String) {
        let url = URL(fileURLWithPath: path)

        // Read file
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            printError("TEMPLATE_INVALID: failed to read file: \(error.localizedDescription)")
            exit(1)
        }

        // Use Importer as single point of parse+validate
        do {
            _ = try TemplateImporter.importTemplate(from: data)
            print("OK")
            exit(0)
        } catch let error as ImportError {
            printError("\(error.category): \(error.message)")
            exit(1)
        } catch {
            printError("TEMPLATE_INVALID: \(error.localizedDescription)")
            exit(1)
        }
    }

    // MARK: - SceneIR Commands

    static func validateSceneIR(at path: String) {
        let url = URL(fileURLWithPath: path)

        // Read file
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            printError("TEMPLATE_INVALID: failed to read file: \(error.localizedDescription)")
            exit(1)
        }

        // Parse SceneIR
        let sceneIR: SceneIR
        do {
            let decoder = JSONDecoder()
            sceneIR = try decoder.decode(SceneIR.self, from: data)
        } catch {
            printError("TEMPLATE_INVALID: failed to parse sceneir: \(error.localizedDescription)")
            exit(1)
        }

        // Validate
        let result = SceneIRValidator.validate(sceneIR)
        switch result {
        case .success:
            print("OK")
            exit(0)
        case .failure(let error):
            printError("\(error.category): \(error.message)")
            exit(1)
        }
    }

    // MARK: - Compile Commands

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

    static func canonicalizeSceneIR(input inputPath: String, output outputPath: String) {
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

        // Parse SceneIR
        let sceneIR: SceneIR
        do {
            let decoder = JSONDecoder()
            sceneIR = try decoder.decode(SceneIR.self, from: data)
        } catch {
            printError("TEMPLATE_INVALID: failed to parse sceneir: \(error.localizedDescription)")
            exit(1)
        }

        // Validate first
        let validationResult = SceneIRValidator.validate(sceneIR)
        switch validationResult {
        case .success:
            break
        case .failure(let error):
            printError("\(error.category): \(error.message)")
            exit(1)
        }

        // Canonicalize
        let canonicalized = SceneIRCanonicalizer.canonicalize(sceneIR)

        // Write output
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let outputData = try encoder.encode(canonicalized)
            try outputData.write(to: outputURL)
            print("OK")
            exit(0)
        } catch {
            printError("TEMPLATE_INVALID: failed to write output: \(error.localizedDescription)")
            exit(1)
        }
    }

    // MARK: - Helpers

    static func printUsage() {
        print("""
        Usage: tve-tool <command> [arguments]

        Commands:
          validate-template <path>              Validate a template.json file
          validate-sceneir <path>               Validate a sceneir.json file
          canonicalize-sceneir <in> <out>       Canonicalize a sceneir.json file
          compile-template <in> <out> [opts]    Compile template to sceneir
          help                                  Show this help message

        compile-template options:
          --scene <sceneId>                     Scene to compile (default: first)
          --mode selected|full                  Mode (full not supported in PR#3)

        Examples:
          tve-tool validate-template /path/to/template.json
          tve-tool validate-sceneir /path/to/sceneir.json
          tve-tool canonicalize-sceneir input.json output.json
          tve-tool compile-template template.json sceneir.json --scene scene1
        """)
    }

    static func printError(_ message: String) {
        fputs("ERROR \(message)\n", stderr)
    }
}
