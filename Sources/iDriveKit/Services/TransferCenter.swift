import Foundation

@MainActor
public final class TransferCenter: ObservableObject {
    @Published public private(set) var transfers: [Transfer] = []

    private let engine: RcloneEngine
    private var queue: [UUID] = []
    private var running: Set<UUID> = []
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var maxConcurrent = 3
    public var onFinished: (() -> Void)?

    public init(engine: RcloneEngine) {
        self.engine = engine
    }

    public var activeCount: Int {
        transfers.filter { !$0.state.isFinished }.count
    }

    public var isBusy: Bool { activeCount > 0 }

    // MARK: - Upload

    public func upload(drive: Drive, localURLs: [URL], remoteDirectory: String, maxConcurrent: Int) {
        self.maxConcurrent = max(1, maxConcurrent)
        var jobs: [(URL, String)] = []
        let fm = FileManager.default
        for url in localURLs {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let base = url.lastPathComponent
                let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles])
                while let child = enumerator?.nextObject() as? URL {
                    guard (try? child.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                    let relative = child.path.replacingOccurrences(of: url.path + "/", with: "")
                    jobs.append((child, join(remoteDirectory, base, relative)))
                }
            } else {
                jobs.append((url, join(remoteDirectory, url.lastPathComponent)))
            }
        }

        for (local, remote) in jobs {
            let size = (try? local.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { Int64($0) } ?? 0
            var transfer = Transfer(
                title: local.lastPathComponent,
                detail: remote,
                direction: .upload,
                state: .queued,
                totalBytes: size,
                driveID: drive.id
            )
            transfer.bytes = 0
            transfers.insert(transfer, at: 0)
            queue.append(transfer.id)
            let transferID = transfer.id
            tasks[transferID] = Task { [weak self] in
                await self?.runUpload(id: transferID, drive: drive, local: local, remote: remote)
            }
        }
        pump()
    }

    // MARK: - Download

    public func download(drive: Drive, entries: [RemoteEntry], to directory: URL) {
        for entry in entries {
            let destination = directory.appendingPathComponent(entry.name)
            var transfer = Transfer(
                title: entry.name,
                detail: entry.path,
                direction: .download,
                state: .queued,
                totalBytes: entry.isDir ? 0 : entry.size,
                driveID: drive.id
            )
            transfer.bytes = 0
            transfers.insert(transfer, at: 0)
            queue.append(transfer.id)
            let transferID = transfer.id
            tasks[transferID] = Task { [weak self] in
                await self?.runDownload(id: transferID, drive: drive, entry: entry, destination: destination)
            }
        }
        pump()
    }

    // MARK: - Scheduling

    private func pump() {
        while running.count < maxConcurrent {
            guard let next = queue.first else { return }
            queue.removeFirst()
            guard transfers.contains(where: { $0.id == next && !$0.state.isFinished }) else { continue }
            running.insert(next)
        }
    }

    private func update(_ id: UUID, _ mutate: (inout Transfer) -> Void) {
        guard let index = transfers.firstIndex(where: { $0.id == id }) else { return }
        mutate(&transfers[index])
    }

    private func finish(_ id: UUID, state: Transfer.State) {
        update(id) {
            $0.state = state
            $0.finishedAt = Date()
            $0.speed = 0
        }
        running.remove(id)
        tasks[id] = nil
        pump()
        onFinished?()
    }

    private func runUpload(id: UUID, drive: Drive, local: URL, remote: String) async {
        guard await waitForSlot(id) else {
            if !(transfers.first { $0.id == id }?.state.isFinished ?? true) {
                finish(id, state: .cancelled)
            }
            return
        }
        update(id) { $0.state = .running; $0.startedAt = Date() }
        let source = local.path
        let target = "\(drive.remoteName):\(remote)"
        do {
            try await engine.copyStreaming(id: id, source: source, destination: target, transfers: 1) { stats in
                Task { @MainActor in
                    self.update(id) { transfer in
                        transfer.bytes = max(transfer.bytes, stats.bytes)
                        if stats.totalBytes > 0 { transfer.totalBytes = stats.totalBytes }
                        transfer.speed = stats.speed
                    }
                }
            }
            finish(id, state: .completed)
        } catch is CancellationError {
            finish(id, state: .cancelled)
        } catch {
            if case ShellError.cancelled = error {
                finish(id, state: .cancelled)
            } else {
                finish(id, state: .failed(error.localizedDescription))
            }
        }
    }

    private func runDownload(id: UUID, drive: Drive, entry: RemoteEntry, destination: URL) async {
        guard await waitForSlot(id) else {
            if !(transfers.first { $0.id == id }?.state.isFinished ?? true) {
                finish(id, state: .cancelled)
            }
            return
        }
        update(id) { $0.state = .running; $0.startedAt = Date() }
        let source = "\(drive.remoteName):\(entry.path)"
        do {
            try await engine.copyStreaming(id: id, source: source, destination: destination.path, transfers: 1) { stats in
                Task { @MainActor in
                    self.update(id) { transfer in
                        transfer.bytes = max(transfer.bytes, stats.bytes)
                        if stats.totalBytes > 0 { transfer.totalBytes = stats.totalBytes }
                        transfer.speed = stats.speed
                    }
                }
            }
            finish(id, state: .completed)
        } catch is CancellationError {
            finish(id, state: .cancelled)
        } catch {
            if case ShellError.cancelled = error {
                finish(id, state: .cancelled)
            } else {
                finish(id, state: .failed(error.localizedDescription))
            }
        }
    }

    /// Waits until `pump()` has granted this transfer a concurrency slot.
    /// Returns `false` when the task was cancelled (or the queue dropped it).
    private func waitForSlot(_ id: UUID) async -> Bool {
        while true {
            if Task.isCancelled { return false }
            guard queue.contains(id) || running.contains(id) else { return false }
            if running.contains(id) { return true }
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
    }

    // MARK: - Control

    public func cancel(_ id: UUID) {
        queue.removeAll { $0 == id }
        tasks[id]?.cancel()
        tasks[id] = nil
        Task { await engine.cancelTransfer(id: id) }
        finish(id, state: .cancelled)
    }

    public func clearFinished() {
        transfers.removeAll { $0.state.isFinished }
    }

    public func remove(_ id: UUID) {
        transfers.removeAll { $0.id == id }
    }

    /// Populates a few sample rows for screenshots and UI automation
    /// (`IDRIVE_SHOW_TRANSFERS=1`). Never called in normal operation.
    public func demoState() {
        let driveID = transfers.first?.driveID
        var running = Transfer(
            title: "hero-banner.psd",
            detail: "Design Assets/hero-banner.psd",
            direction: .upload,
            state: .running,
            totalBytes: 148_000_000,
            speed: 9_400_000,
            driveID: driveID
        )
        running.bytes = 61_200_000
        var second = Transfer(
            title: "Q4-report.pdf",
            detail: "Contracts/Q4-report.pdf",
            direction: .download,
            state: .queued,
            totalBytes: 2_400_000,
            driveID: driveID
        )
        second.bytes = 0
        var done = Transfer(
            title: "beach.png",
            detail: "Photos/beach.png",
            direction: .upload,
            state: .completed,
            bytes: 4_800_000,
            totalBytes: 4_800_000,
            driveID: driveID
        )
        done.finishedAt = Date()
        transfers = [second, running, done]
    }

    // MARK: - Helpers

    private func join(_ components: String...) -> String {
        components
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .filter { !$0.isEmpty }
            .joined(separator: "/")
    }
}
