import Foundation
@testable import SydiaCore

enum Fixture {
    static func data(_ name: String, _ ext: String) throws -> Data {
        let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: name, withExtension: ext)
        guard let url else {
            throw NSError(domain: "Fixture", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing fixture \(name).\(ext)"])
        }
        return try Data(contentsOf: url)
    }

    static func text(_ name: String, _ ext: String) throws -> String {
        String(decoding: try data(name, ext), as: UTF8.self)
    }

    static func sampleRecords(baseURL: URL = URL(string: "https://example.test/")!, sourceID: UUID? = nil) throws -> [PackageRecord] {
        PackagesIndex.parse(try text("Packages", "sample"), sourceID: sourceID, baseURL: baseURL)
    }

    static let baseURL = URL(string: "https://example.test/")!
}
