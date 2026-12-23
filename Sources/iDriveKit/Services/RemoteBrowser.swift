import Foundation
import SwiftUI

@MainActor
public final class RemoteBrowser: ObservableObject {
    public enum SortKey: String, CaseIterable, Identifiable {
        case name, size, modified

        public var id: String { rawValue }
    }

    public enum ViewMode: String, CaseIterable {
        case list, grid
    }

    public let drive: Drive
    private let engine: RcloneEngine

    @Published public var path: String
    @Published public private(set) var entries: [RemoteEntry] = []
    @Published public private(set) var isLoading = false
    @Published public var errorMessage: String?
    @Published public var searchText = ""
    @Published public var sortKey: SortKey = .name
    @Published public var ascending = true
    @Published public var selection: Set<String> = []
    @Published public var viewMode: ViewMode = .list
    @Published public private(set) var isReadOnly: Bool
    @Published public private(set) var lastLoaded: Date?

    private var backStack: [String] = []
    private var forwardStack: [String] = []

    public init(drive: Drive, engine: RcloneEngine) {
        self.drive = drive
        self.engine = engine
        self.path = drive.rootPath
        self.isReadOnly = drive.options.readOnly
    }

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }

    public var breadcrumbs: [(String, String)] {
        var result: [(String, String)] = [(drive.name, drive.rootPath)]
        let root = drive.rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var accumulated = root
        let relative = relativePath
        if !relative.isEmpty {
            for component in relative.split(separator: "/") {
                accumulated = accumulated.isEmpty ? String(component) : accumulated + "/" + component
                result.append((String(component), accumulated))
            }
        }
        return result
    }

    /// Path inside the drive, without the configured root prefix.
    public var relativePath: String {
        let root = drive.rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let full = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if root.isEmpty { return full }
        if full == root { return "" }
        if full.hasPrefix(root + "/") { return String(full.dropFirst(root.count + 1)) }
        return full
    }

    public var visibleEntries: [RemoteEntry] {
        var list = entries
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            list = list.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }
        list.sort { lhs, rhs in
            if lhs.isDir != rhs.isDir { return lhs.isDir }
            let result: ComparisonResult
            switch sortKey {
            case .name:
                result = lhs.name.localizedStandardCompare(rhs.name)
            case .size:
                result = lhs.size == rhs.size ? .orderedSame : (lhs.size < rhs.size ? .orderedAscending : .orderedDescending)
            case .modified:
                let left = lhs.modified ?? .distantPast
                let right = rhs.modified ?? .distantPast
                result = left == right ? .orderedSame : (left < right ? .orderedAscending : .orderedDescending)
            }
            return ascending ? result == .orderedAscending : result == .orderedDescending
        }
        return list
    }

    public var selectedEntries: [RemoteEntry] {
        entries.filter { selection.contains($0.path) }
    }

    // MARK: - Loading

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let listed = try await engine.lsjson(remote: drive.remoteName, path: path)
            entries = listed.map { entry in
                RemoteEntry(
                    path: join(path, entry.name),
                    name: entry.name,
                    isDir: entry.isDir,
                    size: entry.size,
                    modified: entry.modified,
                    mimeType: entry.mimeType
                )
            }
            errorMessage = nil
            lastLoaded = Date()
            selection = selection.filter { id in entries.contains { $0.path == id } }
        } catch {
            errorMessage = error.localizedDescription
            entries = []
        }
    }

    // MARK: - Navigation

    public func open(_ entry: RemoteEntry) {
        guard entry.isDir else { return }
        navigate(to: entry.path)
    }

    public func navigate(to newPath: String) {
        guard newPath != path else { return }
        backStack.append(path)
        forwardStack.removeAll()
        path = newPath
        searchText = ""
        selection = []
        Task { await load() }
    }

    public func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(path)
        path = previous
        Task { await load() }
    }

    public func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(path)
        path = next
        Task { await load() }
    }

    public func goUp() {
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return }
        let root = drive.rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var components = trimmed.split(separator: "/").map(String.init)
        components.removeLast()
        var parent = components.joined(separator: "/")
        if !root.isEmpty, !parent.hasPrefix(root) { parent = root }
        if trimmed == root { return }
        navigate(to: parent)
    }

    public func reloadAfterMountChange(isReadOnly: Bool) {
        self.isReadOnly = isReadOnly
        Task { await load() }
    }

    // MARK: - Mutations

    @discardableResult
    public func createFolder(named name: String) async -> Bool {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return false }
        do {
            try await engine.mkdir(remote: drive.remoteName, path: join(path, clean))
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func rename(_ entry: RemoteEntry, to newName: String) async -> Bool {
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean != entry.name else { return false }
        let parent = (entry.path as NSString).deletingLastPathComponent
        do {
            try await engine.moveTo(remote: drive.remoteName, from: entry.path, to: join(parent, clean))
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    public func delete(_ targets: [RemoteEntry]) async -> Bool {
        var failed: String?
        for entry in targets {
            do {
                if entry.isDir {
                    try await engine.purge(remote: drive.remoteName, path: entry.path)
                } else {
                    try await engine.deleteFile(remote: drive.remoteName, path: entry.path)
                }
            } catch {
                failed = error.localizedDescription
            }
        }
        await load()
        if let failed { errorMessage = failed }
        return failed == nil
    }

    public func makeFolderName() -> String {
        var index = 1
        var candidate = "New Folder"
        let existing = Set(entries.map(\.name))
        while existing.contains(candidate) {
            index += 1
            candidate = "New Folder \(index)"
        }
        return candidate
    }

    // MARK: - Local helpers

    public func localPreviewURL(for entry: RemoteEntry) async throws -> URL {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("iDrivePreview", isDirectory: true)
        AppPaths.ensure(temp)
        let destination = temp.appendingPathComponent(entry.name)
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.removeItem(at: destination)
        }
        try await engine.copyTo(source: "\(drive.remoteName):\(entry.path)", destination: destination.path)
        return destination
    }

    public func join(_ base: String, _ component: String) -> String {
        let left = base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let right = component.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if left.isEmpty { return right }
        if right.isEmpty { return left }
        return left + "/" + right
    }
}
