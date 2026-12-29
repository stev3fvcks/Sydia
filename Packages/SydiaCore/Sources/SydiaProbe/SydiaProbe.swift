#if os(macOS)
import Foundation
import SydiaCore

/// `sydia-probe` — a tiny developer utility that refreshes a repository with
/// the same code the app uses and prints what Sydia would see.
///
/// Usage:
///   swift run sydia-probe https://repo.chariz.com/
///   swift run sydia-probe "deb https://apt.procurs.us/ 3000 main"
@main
struct SydiaProbe {
    static func main() async {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard !arguments.isEmpty else {
            print("usage: sydia-probe <repository-url | \"deb [options] uri suite [components...]\">")
            exit(64)
        }

        let input = arguments.joined(separator: " ")
        let sources: [RepositorySource]
        if input.contains("deb ") || input.contains("Types:") || input.contains("URIs:") {
            sources = RepositorySource.parse(input)
        } else if let normalized = RepositorySource.normalizeURI(input) {
            sources = [RepositorySource(uri: normalized, suite: "./")]
        } else {
            sources = []
        }

        guard !sources.isEmpty else {
            print("error: could not parse a repository from: \(input)")
            exit(65)
        }

        let cacheDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sydia-probe-cache", isDirectory: true)
        let client = RepositoryClient(cacheDirectory: cacheDirectory)

        for source in sources {
            print("== \(source.displayURI) (suite: \(source.suite), \(source.isFlat ? "flat" : "dists"))")
            do {
                let started = Date()
                let result = try await client.refresh(source)
                let elapsed = String(format: "%.2fs", Date().timeIntervalSince(started))
                let catalog = PackageCatalog(records: result.records)
                print("   source:    \(result.sourceName)")
                if let release = result.release {
                    print("   release:   origin=\(release.origin ?? "-") suite=\(release.suite ?? "-") archs=\(release.architectures.joined(separator: ",")) components=\(release.components.joined(separator: ","))")
                } else {
                    print("   release:   (none)")
                }
                print("   records:   \(result.records.count) (\(catalog.uniquePackageCount) unique packages) in \(elapsed)")
                print("   sections:  \(catalog.sections.prefix(6).map { "\($0.name) (\($0.count))" }.joined(separator: ", "))")
                print("   changes:   +\(result.changes.added.count) ~\(result.changes.updated.count) -\(result.changes.removed.count)")

                let query = ProcessInfo.processInfo.environment["SYDIA_PROBE_QUERY"] ?? "cydia"
                let sample = catalog.search(query).prefix(8)
                if !sample.isEmpty {
                    print("   matches:")
                    for record in sample {
                        print("     - \(record.name) \(record.versionString) [\(record.architecture)] \(record.synopsis.prefix(60))")
                    }
                }
            } catch {
                print("   error: \(error.localizedDescription)")
                exit(1)
            }
        }
    }
}
#endif
