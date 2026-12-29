#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
#if os(Windows)
import HashFleetWindowsFileDialog
#elseif canImport(AppKit)
import AppKit
import UniformTypeIdentifiers
#endif

/// System file selection only. The calling feature owns validation, confirmation and I/O.
@MainActor
enum DesktopFilePicker {
    static func open(fileExtension: String, typeName: String) throws -> URL? {
        try select(fileExtension: fileExtension, typeName: typeName, suggestedFilename: nil)
    }

    static func save(suggestedFilename: String, fileExtension: String, typeName: String) throws -> URL? {
        try select(fileExtension: fileExtension, typeName: typeName, suggestedFilename: suggestedFilename)
    }

    private static func select(fileExtension: String, typeName: String, suggestedFilename: String?) throws -> URL? {
        guard !fileExtension.isEmpty, fileExtension.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let url: URL?
        #if os(Windows)
        var path: UnsafeMutablePointer<UInt16>?
        let result = fileExtension.withCString(encodedAs: UTF16.self) { ext in
            typeName.withCString(encodedAs: UTF16.self) { name in
                "*.\(fileExtension)".withCString(encodedAs: UTF16.self) { pattern in
                    (suggestedFilename ?? "").withCString(encodedAs: UTF16.self) { filename in
                        HFDesktopPickFile(suggestedFilename == nil ? 0 : 1, ext, name, pattern, filename, &path)
                    }
                }
            }
        }
        defer { if let path { HFDesktopFreeFilePath(path) } }
        guard result >= 0 else {
            throw NSError(domain: "HashFleet.WindowsFileDialog", code: Int(result), userInfo: [
                NSLocalizedDescriptionKey: "The Windows file picker could not be opened or did not provide a local file."
            ])
        }
        url = path.map { URL(fileURLWithPath: String(decodingCString: $0, as: UTF16.self)) }
        #elseif canImport(AppKit)
        let contentType = UTType(filenameExtension: fileExtension)
        if let suggestedFilename {
            let panel = NSSavePanel()
            panel.allowedContentTypes = contentType.map { [$0] } ?? []
            panel.nameFieldStringValue = suggestedFilename
            url = panel.runModal() == .OK ? panel.url : nil
        } else {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = contentType.map { [$0] } ?? []
            panel.allowsMultipleSelection = false
            panel.canChooseDirectories = false
            url = panel.runModal() == .OK ? panel.url : nil
        }
        #else
        throw CocoaError(.featureUnsupported)
        #endif
        guard let url else { return nil }
        guard url.isFileURL, url.pathExtension.lowercased() == fileExtension else {
            throw CocoaError(.fileReadUnknown)
        }
        return url
    }
}

/// Explicit fixture-only permission for three file formats inside one disposable Windows directory.
/// It never grants device transport or changes a production workspace's picker behavior.
@MainActor
struct DesktopFileAcceptanceScope {
    private let directory: String

    #if DEBUG
    static func windowsEnvironment() -> Self? {
        #if os(Windows)
        guard let directory = ProcessInfo.processInfo.environment["HF_ACCEPTANCE_FILES_DIRECTORY"],
              Self.isFixtureDirectory(directory) else { return nil }
        let scope = Self(directory: directory)
        return scope.isPlainDirectory ? scope : nil
        #else
        return nil
        #endif
    }
    #endif

    static func isFixtureDirectory(_ path: String) -> Bool {
        let prefix = #"C:\src\hf-screen-files-"#
        return path.hasPrefix(prefix) && path.utf8.count == prefix.utf8.count + 8 &&
            path.dropFirst(prefix.count).utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    static func isFixtureLeaf(_ leaf: String, fileExtension: String) -> Bool {
        let suffix = ".\(fileExtension)"
        guard ["csv", "pdf", "json"].contains(fileExtension), leaf.hasSuffix(suffix) else { return false }
        let stem = leaf.dropLast(suffix.count)
        guard (1...80).contains(stem.utf8.count), !stem.hasSuffix("-"),
              !["CON", "PRN", "AUX", "NUL"].contains(stem.uppercased()) else { return false }
        let reserved = stem.count == 4 && (stem.uppercased().hasPrefix("COM") || stem.uppercased().hasPrefix("LPT"))
            && stem.utf8.last.map { (48...57).contains($0) } == true
        return !reserved && stem.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45
        }
    }

    private var isPlainDirectory: Bool {
        #if os(Windows) && DEBUG
        let src = #"C:\src"#.withCString(encodedAs: UTF16.self) { HFDesktopFixtureDirectoryIsPlain($0) != 0 }
        return src && directory.withCString(encodedAs: UTF16.self) { HFDesktopFixtureDirectoryIsPlain($0) != 0 }
        #else
        false
        #endif
    }

    func openBackup() throws -> URL? {
        guard isPlainDirectory else { throw CocoaError(.fileReadNoPermission) }
        return try admit(DesktopFilePicker.open(fileExtension: "json", typeName: "Hash Fleet backup"),
                         fileExtension: "json", allowMissing: false)
    }

    func save(name: String, fileExtension: String, typeName: String) throws -> URL? {
        guard isPlainDirectory else { throw CocoaError(.fileWriteNoPermission) }
        return try admit(DesktopFilePicker.save(suggestedFilename: name, fileExtension: fileExtension, typeName: typeName),
                         fileExtension: fileExtension, allowMissing: true)
    }

    private func admit(_ url: URL?, fileExtension: String, allowMissing: Bool) throws -> URL? {
        guard let url else { return nil }
        #if os(Windows) && DEBUG
        let leaf = url.lastPathComponent
        let exact = directory + "\\" + leaf
        guard isPlainDirectory, Self.isFixtureLeaf(leaf, fileExtension: fileExtension),
              url == URL(fileURLWithPath: exact),
              exact.withCString(encodedAs: UTF16.self, { HFDesktopFixtureFileIsPlain($0, allowMissing ? 1 : 0) != 0 }) else {
            throw CocoaError(.fileReadNoPermission)
        }
        return url
        #else
        throw CocoaError(.featureUnsupported)
        #endif
    }
}
#endif
