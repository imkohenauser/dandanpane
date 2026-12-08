import Foundation

/// Reads and writes `LayoutDocument` as JSON.
public struct LayoutStore: Sendable {
    public enum StoreError: Error, Equatable {
        /// The file was written by a newer DanDanPane.
        case unsupportedVersion(Int)
    }

    public enum LoadOutcome: Equatable, Sendable {
        case loaded(LayoutDocument)
        case missing
        /// A v2 file was converted to the current schema. Save it to finish the migration.
        case migrated(LayoutDocument, fromVersion: Int)
        /// An older prototype schema was found and discarded without migration.
        case discardedLegacy(version: Int)
    }

    private struct VersionHeader: Decodable {
        let version: Int
    }

    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `~/Library/Application Support/DanDanPane/layouts.json`
    public static func defaultFileURL() -> URL {
        URL.applicationSupportDirectory
            .appending(path: "DanDanPane", directoryHint: .isDirectory)
            .appending(path: "layouts.json", directoryHint: .notDirectory)
    }

    /// Loads `LayoutDocument` from disk.
    ///
    /// - Returns `.missing` when no file exists yet.
    /// - Returns `.migrated` for a v2 file (shared layouts), copied to every recorded display.
    /// - Returns `.discardedLegacy` for v1 prototype files.
    /// - Throws `StoreError.unsupportedVersion` when written by a newer version.
    /// - Throws decoding errors when a current-version file is malformed.
    public func load() throws -> LoadOutcome {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            return .missing
        }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        let header = try decoder.decode(VersionHeader.self, from: data)
        if header.version > LayoutDocument.currentVersion {
            throw StoreError.unsupportedVersion(header.version)
        }
        if header.version == 2 {
            let legacy = try decoder.decode(LayoutDocumentV2.self, from: data)
            return .migrated(legacy.migrated(), fromVersion: 2)
        }
        if header.version < LayoutDocument.currentVersion {
            return .discardedLegacy(version: header.version)
        }
        let document = try decoder.decode(LayoutDocument.self, from: data)
        return .loaded(document)
    }

    /// Moves the current file aside, next to it, as `layouts.broken-<yyyyMMdd-HHmmss>.json`, so that
    /// a fresh file can be written without losing the old one. A number is added if that name is taken.
    /// - Returns: The backup's location, or `nil` when there was no file to move.
    @discardableResult
    public func moveAside(date: Date = .now) throws -> URL? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: date)

        let directory = fileURL.deletingLastPathComponent()
        let stem = fileURL.deletingPathExtension().lastPathComponent
        let ext = fileURL.pathExtension
        func candidate(_ suffix: String) -> URL {
            let name = "\(stem).broken-\(stamp)\(suffix)" + (ext.isEmpty ? "" : ".\(ext)")
            return directory.appending(path: name, directoryHint: .notDirectory)
        }

        var backup = candidate("")
        var number = 2
        while fileManager.fileExists(atPath: backup.path(percentEncoded: false)) {
            backup = candidate("-\(number)")
            number += 1
        }
        try fileManager.moveItem(at: fileURL, to: backup)
        return backup
    }

    public func save(_ document: LayoutDocument) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(document).write(to: fileURL, options: .atomic)
    }
}
