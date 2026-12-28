import Foundation

/// Built-in repository list shipped with Sydia.
///
/// The defaults are public, modern repositories. Fixed UUIDs keep cached
/// indexes valid across launches and when the default list is restored.
public enum DefaultSources {
    private static let sydiaID = UUID(uuidString: "6F0C3D5A-2C7B-4B1E-9E7A-0A1B2C3D4E00")!
    private static let charizID = UUID(uuidString: "6F0C3D5A-2C7B-4B1E-9E7A-0A1B2C3D4E01")!
    private static let havocID = UUID(uuidString: "6F0C3D5A-2C7B-4B1E-9E7A-0A1B2C3D4E02")!
    private static let elleKitID = UUID(uuidString: "6F0C3D5A-2C7B-4B1E-9E7A-0A1B2C3D4E03")!
    private static let procursusID = UUID(uuidString: "6F0C3D5A-2C7B-4B1E-9E7A-0A1B2C3D4E04")!

    public static func make() -> [RepositorySource] {
        [
            RepositorySource(
                id: sydiaID,
                uri: "https://repo.sydia.dev/",
                suite: "stable",
                components: ["main"],
                label: "Sydia",
                isBuiltIn: true
            ),
            RepositorySource(
                id: charizID,
                uri: "https://repo.chariz.com/",
                suite: "./",
                label: "Chariz",
                isBuiltIn: true
            ),
            RepositorySource(
                id: havocID,
                uri: "https://havoc.app/",
                suite: "./",
                label: "Havoc",
                isBuiltIn: true
            ),
            RepositorySource(
                id: elleKitID,
                uri: "https://ellekit.space/",
                suite: "./",
                label: "ElleKit",
                isBuiltIn: true
            ),
            RepositorySource(
                id: procursusID,
                uri: "https://apt.procurs.us/",
                suite: "3000",
                components: ["main"],
                label: "Procursus",
                isBuiltIn: true
            ),
        ]
    }

    /// The same defaults in APT `sources.list` syntax, shown in Settings.
    public static let sourceListText = """
    # Sydia default sources (APT one-line format)
    deb https://repo.sydia.dev/ stable main
    deb https://repo.chariz.com/ ./
    deb https://havoc.app/ ./
    deb https://ellekit.space/ ./
    deb https://apt.procurs.us/ 3000 main
    """
}
