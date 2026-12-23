import AppKit
import SwiftUI

public struct FileBrowserView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    @ObservedObject private var browser: RemoteBrowser

    @UIState private var showNewFolder = false
    @UIState private var newFolderName = ""
    @UIState private var renameTarget: RemoteEntry?
    @UIState private var renameName = ""
    @UIState private var deleteTargets: [RemoteEntry] = []
    @UIState private var showDeleteConfirm = false
    @UIState private var previewing: String?
    @UIState private var lastActiveTransfers = 0
    @UIState private var dropTargeted = false

    public init(browser: RemoteBrowser) {
        self.browser = browser
    }

    public var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let error = browser.errorMessage {
                ErrorBanner(message: error, onDismiss: { browser.errorMessage = nil })
            }
            content
                .overlay {
                    if dropTargeted {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [7]))
                            .background(Theme.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay {
                                Label(loc.t("Upload"), systemImage: "arrow.up.doc.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                            }
                            .padding(8)
                            .allowsHitTesting(false)
                    }
                }
            Divider().opacity(0.5)
            footer
        }
        .task {
            if browser.entries.isEmpty { await browser.load() }
        }
        .onChange(of: model.transfers.activeCount) { count in
            if lastActiveTransfers > 0 && count == 0 {
                Task { await browser.load() }
            }
            lastActiveTransfers = count
        }
        .onChange(of: model.state(browser.drive.id)) { state in
            if state.isMounted, let path = state.mountPath {
                let relative = browser.relativePath
                model.log.log("\(browser.drive.name) is ready at \(relative.isEmpty ? path : path + "/" + relative)")
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !browser.isReadOnly else { return false }
            upload(urls)
            return true
        } isTargeted: { targeted in
            dropTargeted = targeted && !browser.isReadOnly
        }
        .sheet(isPresented: $showNewFolder) {
            nameSheet(
                title: loc.t("New folder"),
                placeholder: loc.t("Folder"),
                text: $newFolderName,
                confirm: loc.t("Continue")
            ) {
                let name = newFolderName
                Task {
                    if await browser.createFolder(named: name) {
                        model.toast = loc.t("Folder")
                    }
                }
            }
        }
        .sheet(item: $renameTarget) { entry in
            nameSheet(
                title: loc.t("Rename"),
                placeholder: entry.name,
                text: $renameName,
                confirm: loc.t("Save")
            ) {
                let name = renameName
                Task { _ = await browser.rename(entry, to: name) }
            }
        }
        .confirmationDialog(
            deleteTargets.count > 1 ? "\(loc.t("Delete")) \(deleteTargets.count)?" : "\(loc.t("Delete")) \(deleteTargets.first?.name ?? "")?",
            isPresented: $showDeleteConfirm
        ) {
            Button(loc.t("Delete"), role: .destructive) {
                let targets = deleteTargets
                deleteTargets = []
                Task { _ = await browser.delete(targets) }
            }
            Button(loc.t("Cancel"), role: .cancel) { deleteTargets = [] }
        } message: {
            Text(loc.t("This removes the selected items from the cloud. This cannot be undone."))
        }
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: 6) {
            IconButton("chevron.left", help: loc.t("Back")) { browser.goBack() }
                .disabled(!browser.canGoBack)
            IconButton("chevron.right", help: loc.t("Continue")) { browser.goForward() }
                .disabled(!browser.canGoForward)
            IconButton("arrow.up", help: loc.t("Path")) { browser.goUp() }
                .disabled(browser.relativePath.isEmpty)

            breadcrumbs
                .frame(maxWidth: 420, alignment: .leading)

            Spacer(minLength: 8)

            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                TextField(loc.t("Search"), text: $browser.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                if !browser.searchText.isEmpty {
                    Button {
                        browser.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 10))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(width: 150)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )

            IconButton(browser.viewMode == .list ? "square.grid.2x2" : "list.bullet", help: loc.t("Overview")) {
                browser.viewMode = browser.viewMode == .list ? .grid : .list
            }
            IconButton("arrow.clockwise", help: loc.t("Refresh")) {
                Task { await browser.load() }
            }
            IconButton("folder.badge.plus", help: loc.t("New folder")) {
                newFolderName = browser.makeFolderName()
                showNewFolder = true
            }
            .disabled(browser.isReadOnly)

            Button {
                chooseFiles()
            } label: {
                Label(loc.t("Upload"), systemImage: "arrow.up.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .controlSize(.small)
            .disabled(browser.isReadOnly)
            .help(browser.isReadOnly ? loc.t("This drive is read-only.") : loc.t("Upload"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    private var breadcrumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(Array(browser.breadcrumbs.enumerated()), id: \.offset) { index, crumb in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.tertiary)
                    }
                    Button {
                        browser.navigate(to: crumb.1)
                    } label: {
                        Text(crumb.0)
                            .font(.system(size: 11, weight: index == browser.breadcrumbs.count - 1 ? .semibold : .regular))
                            .foregroundStyle(index == browser.breadcrumbs.count - 1 ? Color.primary : Color.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(index == browser.breadcrumbs.count - 1 ? Color.primary.opacity(0.07) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if browser.isLoading && browser.entries.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text(loc.t("Loading…"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if browser.visibleEntries.isEmpty {
            EmptyState(
                symbol: browser.searchText.isEmpty ? "folder" : "magnifyingglass",
                title: browser.searchText.isEmpty ? loc.t("This folder is empty") : loc.t("Search"),
                message: browser.searchText.isEmpty ? loc.t("Upload files or drag them here.") : loc.t("Nothing matches your search."),
                actionTitle: browser.searchText.isEmpty && !browser.isReadOnly ? loc.t("Upload") : nil,
                action: browser.searchText.isEmpty && !browser.isReadOnly ? { chooseFiles() } : nil
            )
        } else if browser.viewMode == .list {
            listView
        } else {
            gridView
        }
    }

    private var listView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                sortButton(loc.t("Name"), key: .name)
                Spacer(minLength: 0)
                sortButton(loc.t("Size"), key: .size)
                    .frame(width: 88, alignment: .trailing)
                sortButton(loc.t("Modified"), key: .modified)
                    .frame(width: 140, alignment: .leading)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.03))

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(browser.visibleEntries) { entry in
                        FileRow(entry: entry, selected: browser.selection.contains(entry.path))
                            .onTapGesture(count: 2) { open(entry) }
                            .onTapGesture { toggleSelection(entry) }
                            .contextMenu { contextMenu(for: entry) }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var gridView: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 12) {
                ForEach(browser.visibleEntries) { entry in
                    FileTile(entry: entry, selected: browser.selection.contains(entry.path))
                        .onTapGesture(count: 2) { open(entry) }
                        .onTapGesture { toggleSelection(entry) }
                        .contextMenu { contextMenu(for: entry) }
                }
            }
            .padding(16)
        }
    }

    private func sortButton(_ title: String, key: RemoteBrowser.SortKey) -> some View {
        Button {
            if browser.sortKey == key {
                browser.ascending.toggle()
            } else {
                browser.sortKey = key
                browser.ascending = true
            }
        } label: {
            HStack(spacing: 3) {
                Text(title)
                if browser.sortKey == key {
                    Image(systemName: browser.ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                }
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(browser.sortKey == key ? Theme.accent : Color.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func contextMenu(for entry: RemoteEntry) -> some View {
        if entry.isDir {
            Button(loc.t("Open")) { open(entry) }
        } else {
            Button(loc.t("Open")) { open(entry) }
            Button(loc.t("Download")) { download([entry]) }
        }
        Divider()
        Button(loc.t("Rename")) {
            renameName = entry.name
            renameTarget = entry
        }
        .disabled(browser.isReadOnly)
        Button(loc.t("Delete"), role: .destructive) {
            deleteTargets = [entry]
            showDeleteConfirm = true
        }
        .disabled(browser.isReadOnly)
        Divider()
        Button(loc.t("Copy path")) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(entry.path, forType: .string)
            model.toast = loc.t("Copied")
        }
        Button(loc.t("Reveal in Finder")) { revealInFinder(entry) }
            .disabled(!model.state(browser.drive.id).isMounted)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("\(browser.visibleEntries.count) \(loc.t("Files").lowercased())")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            if !browser.selection.isEmpty {
                Text("· \(browser.selection.count) \(loc.t("Selected").lowercased())")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Button {
                    let selected = browser.selectedEntries
                    if !selected.isEmpty {
                        deleteTargets = selected
                        showDeleteConfirm = true
                    }
                } label: {
                    Text(loc.t("Delete")).font(.system(size: 10, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.danger)
                .disabled(browser.isReadOnly)
            }
            if browser.isReadOnly {
                Label(loc.t("Read-only"), systemImage: "lock.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let last = browser.lastLoaded {
                Text("\(loc.t("Refresh")): \(Fmt.relativeDate(last))")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            Text(browser.path.isEmpty ? "/" : "/" + browser.path)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(.bar)
    }

    // MARK: - Actions

    private func toggleSelection(_ entry: RemoteEntry) {
        let modifiers = NSEvent.modifierFlags
        if modifiers.contains(.command) {
            if browser.selection.contains(entry.path) {
                browser.selection.remove(entry.path)
            } else {
                browser.selection.insert(entry.path)
            }
        } else if modifiers.contains(.shift) {
            browser.selection.insert(entry.path)
        } else {
            browser.selection = [entry.path]
        }
    }

    private func open(_ entry: RemoteEntry) {
        if entry.isDir {
            browser.open(entry)
        } else {
            preview(entry)
        }
    }

    private func preview(_ entry: RemoteEntry) {
        guard previewing == nil else { return }
        previewing = entry.path
        Task {
            defer { previewing = nil }
            do {
                let url = try await browser.localPreviewURL(for: entry)
                NSWorkspace.shared.open(url)
            } catch {
                browser.errorMessage = error.localizedDescription
            }
        }
    }

    private func revealInFinder(_ entry: RemoteEntry) {
        guard let mount = model.state(browser.drive.id).mountPath else { return }
        let path = entry.path.hasPrefix(browser.drive.rootPath) && !browser.drive.rootPath.isEmpty
            ? entry.path
            : browser.join(browser.drive.rootPath, entry.path)
        let target = mount + "/" + path
        if FileManager.default.fileExists(atPath: target) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: target)])
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: mount))
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = loc.t("Upload")
        panel.message = loc.t("Upload")
        if panel.runModal() == .OK {
            upload(panel.urls)
        }
    }

    private func upload(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        model.transfers.upload(
            drive: browser.drive,
            localURLs: urls,
            remoteDirectory: browser.path,
            maxConcurrent: model.settings.concurrentTransfers
        )
        model.toast = "↑ \(urls.count) → \(browser.path.isEmpty ? "/" : "/" + browser.path)"
    }

    private func download(_ entries: [RemoteEntry]) {
        guard !entries.isEmpty else { return }
        let directory = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        model.transfers.download(drive: browser.drive, entries: entries, to: directory)
        model.toast = "↓ \(directory.path)"
    }

    private func nameSheet(title: String, placeholder: String, text: Binding<String>, confirm: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.system(size: 15, weight: .semibold))
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    action()
                    dismissSheet()
                }
            HStack {
                Spacer()
                Button(loc.t("Cancel")) { dismissSheet() }
                    .keyboardShortcut(.cancelAction)
                Button(confirm) {
                    action()
                    dismissSheet()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private func dismissSheet() {
        showNewFolder = false
        renameTarget = nil
    }
}

// MARK: - Rows

struct FileRow: View {
    let entry: RemoteEntry
    let selected: Bool
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: FileIcon.symbol(for: entry))
                .font(.system(size: 13))
                .foregroundStyle(FileIcon.tint(for: entry))
                .frame(width: 18)
            Text(entry.name)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text(Fmt.fileSize(entry.size, isDir: entry.isDir))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 88, alignment: .trailing)
            Text(entry.isDir ? "—" : Fmt.date(entry.modified))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 140, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 5)
        .background(selected ? Theme.accent.opacity(0.13) : Color.clear)
        .contentShape(Rectangle())
    }
}

struct FileTile: View {
    let entry: RemoteEntry
    let selected: Bool

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(FileIcon.tint(for: entry).opacity(0.12))
                Image(systemName: FileIcon.symbol(for: entry))
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(FileIcon.tint(for: entry))
            }
            .frame(width: 58, height: 50)
            Text(entry.name)
                .font(.system(size: 10.5))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .truncationMode(.middle)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.14) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(selected ? Theme.accent.opacity(0.5) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

enum FileIcon {
    static func symbol(for entry: RemoteEntry) -> String {
        if entry.isDir { return "folder.fill" }
        let ext = (entry.name as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "gif", "heic", "webp", "svg", "tiff", "bmp": return "photo.fill"
        case "mp4", "mov", "mkv", "avi", "webm", "m4v": return "film.fill"
        case "mp3", "wav", "flac", "aac", "m4a", "ogg": return "music.note"
        case "zip", "rar", "7z", "tar", "gz", "bz2": return "doc.zipper"
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx", "pages", "rtf", "txt", "md": return "doc.text.fill"
        case "xls", "xlsx", "numbers", "csv": return "tablecells.fill"
        case "ppt", "pptx", "key": return "play.rectangle.fill"
        case "swift", "js", "ts", "py", "go", "rs", "c", "cpp", "h", "java", "kt", "rb", "sh", "json", "yml", "yaml", "html", "css", "xml": return "chevron.left.forwardslash.chevron.right"
        case "app", "dmg", "pkg": return "shippingbox.fill"
        default: return "doc.fill"
        }
    }

    static func tint(for entry: RemoteEntry) -> Color {
        if entry.isDir { return Theme.accent }
        let ext = (entry.name as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "gif", "heic", "webp", "svg", "tiff", "bmp": return .pink
        case "mp4", "mov", "mkv", "avi", "webm", "m4v": return .purple
        case "mp3", "wav", "flac", "aac", "m4a", "ogg": return .orange
        case "zip", "rar", "7z", "tar", "gz", "bz2": return .brown
        case "pdf": return .red
        case "doc", "docx", "pages", "rtf", "txt", "md": return .blue
        case "xls", "xlsx", "numbers", "csv": return .green
        case "ppt", "pptx", "key": return .orange
        default: return Color.secondary
        }
    }
}
