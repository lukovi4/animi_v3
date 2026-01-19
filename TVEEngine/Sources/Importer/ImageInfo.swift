import Foundation

/// PR#21-fixup: Image metadata extracted during load_image stage.
/// Shared type used by TemplateSmokeRunner and TemplateToSceneIRCompiler.
public struct ImageInfo: Equatable {
    public let width: Int
    public let height: Int
    public let filename: String

    public init(width: Int, height: Int, filename: String) {
        self.width = width
        self.height = height
        self.filename = filename
    }
}
