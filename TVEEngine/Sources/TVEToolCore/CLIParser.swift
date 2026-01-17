// TVEToolCore - internal module for tve-tool CLI parsing.
// SPM limitation: cannot test executable targets with @main attribute directly.
// Error: "'main' attribute cannot be used in a module that contains top-level code"
// Otherwise this code would live in Sources/tve-tool/.

import Foundation
import CoreTypes

/// Options for compile-template command.
/// Note: public for access from tve-tool executable, not exported as library API.
public struct CompileOptions: Equatable {
    public var sceneId: String?
    public var mode: String?

    public init(sceneId: String? = nil, mode: String? = nil) {
        self.sceneId = sceneId
        self.mode = mode
    }
}

/// CLI argument parser for tve-tool.
/// Note: public for access from tve-tool executable, not exported as library API.
public enum CLIParser {

    /// Parses compile-template options from command line arguments.
    /// - Parameter args: Arguments after `compile-template <in> <out>`.
    /// - Returns: Parsed CompileOptions.
    /// - Throws: ImportError.templateInvalid for invalid arguments.
    public static func parseCompileOptions(_ args: [String]) throws -> CompileOptions {
        var options = CompileOptions()
        var i = 0

        while i < args.count {
            let arg = args[i]

            // Must be a flag starting with --
            guard arg.hasPrefix("--") else {
                throw ImportError.templateInvalid(
                    message: "unknown option '\(arg)'"
                )
            }

            switch arg {
            case "--scene":
                // Require value
                guard i + 1 < args.count else {
                    throw ImportError.templateInvalid(
                        message: "--scene requires a value"
                    )
                }
                let value = args[i + 1]
                // Value should not be another flag
                if value.hasPrefix("--") {
                    throw ImportError.templateInvalid(
                        message: "--scene requires a value"
                    )
                }
                options.sceneId = value
                i += 2

            case "--mode":
                // Require value
                guard i + 1 < args.count else {
                    throw ImportError.templateInvalid(
                        message: "--mode requires a value"
                    )
                }
                let value = args[i + 1]
                // Value should not be another flag
                if value.hasPrefix("--") {
                    throw ImportError.templateInvalid(
                        message: "--mode requires a value"
                    )
                }
                // Validate mode value
                switch value {
                case "selected":
                    options.mode = value
                case "full":
                    throw ImportError.templateInvalid(
                        message: "mode 'full' not supported in PR#3"
                    )
                default:
                    throw ImportError.templateInvalid(
                        message: "unknown mode '\(value)'"
                    )
                }
                i += 2

            default:
                throw ImportError.templateInvalid(
                    message: "unknown option '\(arg)'"
                )
            }
        }

        return options
    }
}
