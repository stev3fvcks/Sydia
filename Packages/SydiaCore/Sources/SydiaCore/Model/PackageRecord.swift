import Foundation

/// A single package version as described by one repository's `Packages` index.
public struct PackageRecord: Sendable, Hashable, Codable, Identifiable {
    public var name: String
    public var versionString: String
    public var version: DebianVersion
    public var architecture: String
    /// The `Name:` field, used for display when present.
    public var displayName: String?
    public var maintainer: String?
    public var author: String?
    public var section: String?
    public var priority: String?
    public var synopsis: String
    public var longDescription: String?
    public var homepage: String?
    public var depiction: String?
    public var sileoDepiction: String?
    /// Fully resolved absolute icon URL (http/https), when available.
    public var iconURL: String?
    public var installedSizeKiB: Int?
    public var downloadSize: Int?
    public var filename: String?
    public var sha256: String?
    public var sha1: String?
    public var md5: String?
    public var tags: [String]
    public var depends: [Dependency]
    public var preDepends: [Dependency]
    public var recommends: [Dependency]
    public var suggests: [Dependency]
    public var conflicts: [Dependency]
    public var breaks: [Dependency]
    public var replaces: [Dependency]
    public var provides: [Dependency]
    public var isEssential: Bool
    public var sourceID: UUID?
    public var baseURL: URL?

    public var id: String { "\(name):\(architecture):\(versionString)" }

    public var title: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return name
    }

    public var sectionName: String {
        guard let section, !section.isEmpty else { return "Uncategorized" }
        return section
    }

    /// Absolute URL of the `.deb` archive, resolved against the repository base.
    public var downloadURL: URL? {
        guard let filename, !filename.isEmpty else { return nil }
        if let absolute = URL(string: filename), absolute.scheme != nil { return absolute }
        guard let baseURL else { return nil }
        return URL(string: filename, relativeTo: baseURL)?.absoluteURL
    }

    public var icon: URL? {
        guard let iconURL, let url = URL(string: iconURL), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }
        return url
    }

    /// Direct dependencies that must be installed alongside this package.
    public var requiredDependencies: [Dependency] { preDepends + depends }

    public init(
        name: String,
        version: DebianVersion,
        architecture: String,
        synopsis: String = "",
        section: String? = nil,
        sourceID: UUID? = nil,
        baseURL: URL? = nil
    ) {
        self.name = name
        self.version = version
        self.versionString = version.description
        self.architecture = architecture
        self.synopsis = synopsis
        self.section = section
        self.synopsis = synopsis
        self.tags = []
        self.depends = []
        self.preDepends = []
        self.recommends = []
        self.suggests = []
        self.conflicts = []
        self.breaks = []
        self.replaces = []
        self.provides = []
        self.isEssential = false
        self.sourceID = sourceID
        self.baseURL = baseURL
    }

    /// Builds a record from a `Packages` stanza. Returns `nil` when the
    /// mandatory `Package`, `Version` or `Architecture` fields are missing or
    /// unparseable.
    public init?(stanza: ControlStanza, sourceID: UUID? = nil, baseURL: URL? = nil) {
        guard let name = stanza["Package"]?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
              let versionString = stanza["Version"]?.trimmingCharacters(in: .whitespaces),
              let version = DebianVersion(versionString),
              let architecture = stanza["Architecture"]?.trimmingCharacters(in: .whitespaces), !architecture.isEmpty
        else { return nil }

        self.name = name
        self.versionString = version.description
        self.version = version
        self.architecture = architecture
        self.displayName = stanza["Name"]?.nilIfBlank
        self.maintainer = stanza["Maintainer"]?.nilIfBlank
        self.author = stanza["Author"]?.nilIfBlank
        self.section = stanza["Section"]?.nilIfBlank
        self.priority = stanza["Priority"]?.nilIfBlank

        let description = stanza["Description"] ?? ""
        if let newline = description.firstIndex(of: "\n") {
            self.synopsis = String(description[..<newline]).trimmingCharacters(in: .whitespaces)
            let body = String(description[description.index(after: newline)...])
            self.longDescription = body.nilIfBlank
        } else {
            self.synopsis = description.trimmingCharacters(in: .whitespaces)
            self.longDescription = nil
        }

        self.homepage = stanza["Homepage"]?.nilIfBlank
        self.depiction = stanza["Depiction"]?.nilIfBlank
        self.sileoDepiction = stanza["SileoDepiction"]?.nilIfBlank
        self.iconURL = PackageRecord.resolveIcon(stanza["Icon"]?.nilIfBlank, baseURL: baseURL)
        self.installedSizeKiB = stanza["Installed-Size"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        self.downloadSize = stanza["Size"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        self.filename = stanza["Filename"]?.nilIfBlank
        self.sha256 = stanza["SHA256"]?.nilIfBlank?.lowercased()
        self.sha1 = stanza["SHA1"]?.nilIfBlank?.lowercased()
        self.md5 = stanza["MD5sum"]?.nilIfBlank?.lowercased() ?? stanza["MD5Sum"]?.nilIfBlank?.lowercased()
        self.tags = (stanza.singleLine("Tag") ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        self.depends = Dependency.parseList(stanza.singleLine("Depends") ?? "")
        self.preDepends = Dependency.parseList(stanza.singleLine("Pre-Depends") ?? "")
        self.recommends = Dependency.parseList(stanza.singleLine("Recommends") ?? "")
        self.suggests = Dependency.parseList(stanza.singleLine("Suggests") ?? "")
        self.conflicts = Dependency.parseList(stanza.singleLine("Conflicts") ?? "")
        self.breaks = Dependency.parseList(stanza.singleLine("Breaks") ?? "")
        self.replaces = Dependency.parseList(stanza.singleLine("Replaces") ?? "")
        self.provides = Dependency.parseList(stanza.singleLine("Provides") ?? "")
        let essential = stanza["Essential"]?.trimmingCharacters(in: .whitespaces).lowercased()
        self.isEssential = essential == "yes" || essential == "true"
        self.sourceID = sourceID
        self.baseURL = baseURL
    }

    private static func resolveIcon(_ raw: String?, baseURL: URL?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if let absolute = URL(string: raw), let scheme = absolute.scheme?.lowercased() {
            guard scheme == "http" || scheme == "https" else { return nil }
            return absolute.absoluteString
        }
        guard let baseURL else { return nil }
        return URL(string: raw, relativeTo: baseURL)?.absoluteURL.absoluteString
    }

    // MARK: - Dependency satisfaction

    /// Whether this package satisfies a single alternative, either by its real
    /// name or through a `Provides` entry.
    ///
    /// Versioned dependencies require a versioned `Provides` whose version
    /// satisfies the constraint (matching dpkg and APT).
    public func satisfies(_ alternative: DependencyAlternative) -> Bool {
        if name.caseInsensitiveCompare(alternative.name) == .orderedSame {
            guard let constraint = alternative.constraint else { return true }
            return constraint.isSatisfied(by: version)
        }
        for provide in provides {
            for provided in provide.alternatives where provided.name.caseInsensitiveCompare(alternative.name) == .orderedSame {
                guard let constraint = alternative.constraint else { return true }
                if let providedVersion = provided.constraint?.version {
                    return constraint.isSatisfied(by: providedVersion)
                }
            }
        }
        return false
    }

    public func satisfies(_ dependency: Dependency) -> Bool {
        dependency.alternatives.contains { satisfies($0) }
    }
}

extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
