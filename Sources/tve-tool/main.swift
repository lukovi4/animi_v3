import Foundation
import CoreTypes
import Importer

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

        case "help", "--help", "-h":
            printUsage()
            exit(0)

        default:
            printError("unknown command: \(command)")
            printUsage()
            exit(1)
        }
    }

    // MARK: - Commands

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

    // MARK: - Helpers

    static func printUsage() {
        print("""
        Usage: tve-tool <command> [arguments]

        Commands:
          validate-template <path>   Validate a template.json file
          help                       Show this help message

        Examples:
          tve-tool validate-template /path/to/template.json
        """)
    }

    static func printError(_ message: String) {
        fputs("ERROR \(message)\n", stderr)
    }
}
