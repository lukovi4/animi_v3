import XCTest
import Foundation
@testable import LottieImport

/// PR#12: Tests for decode-compat fields to ensure real Lottie files can be parsed.
final class LottieDecodingCompatTests: XCTestCase {

    // MARK: - D1: Test real_4.json decodes without failure

    func testDecodeReal4_DoesNotFail() throws {
        // Load real_4.json from RealInputs via Bundle.module
        guard let url = Bundle.module.url(forResource: "real_4", withExtension: "json", subdirectory: "RealInputs") else {
            XCTFail("Could not find real_4.json in RealInputs")
            return
        }
        let data = try Data(contentsOf: url)

        // Should not throw
        XCTAssertNoThrow(try JSONDecoder().decode(LottieAnimation.self, from: data))
    }

    // MARK: - D2: Test unknown fields are ignored or captured

    func testDecodeUnknownFields_AreIgnoredOrCaptured() throws {
        // Mini JSON with decode-compat fields
        let json = """
        {
            "v": "5.12.1",
            "fr": 30,
            "ip": 0,
            "op": 90,
            "w": 1080,
            "h": 1920,
            "ddd": 0,
            "props": {"k": "v"},
            "layers": [
                {
                    "ty": 2,
                    "ind": 1,
                    "ip": 0,
                    "op": 90,
                    "ddd": 0,
                    "cl": "test",
                    "w": 500,
                    "h": 500,
                    "td": 1,
                    "ct": 1,
                    "tp": 2,
                    "refId": "img_001",
                    "ks": {
                        "p": {"a": 0, "k": [10, 20, 30], "ix": 2, "l": 2}
                    }
                }
            ],
            "assets": [
                {
                    "id": "img_001",
                    "w": 500,
                    "h": 500,
                    "p": "test.png",
                    "nm": "Test Asset",
                    "fr": 30
                }
            ]
        }
        """

        let data = json.data(using: .utf8)!

        // Should not throw
        XCTAssertNoThrow(try JSONDecoder().decode(LottieAnimation.self, from: data))
    }
}
