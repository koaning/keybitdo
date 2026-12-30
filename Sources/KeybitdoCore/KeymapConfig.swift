import Darwin
import Foundation

/// Persisted JSON configuration for `keybitdo`.
public struct KeymapConfig: Codable, Equatable {
    public var deadzone: Double?
    public var map: [String: String]

    public init(deadzone: Double? = 0.5, map: [String: String] = [:]) {
        self.deadzone = deadzone
        self.map = map
    }

    public static func load(from path: String) throws -> KeymapConfig {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        return try JSONDecoder().decode(KeymapConfig.self, from: data)
    }

    public func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(self)
        data.append(0x0A) // trailing newline
        return data
    }

    @discardableResult
    public func save(to path: String) throws -> Data {
        let data = try encodedData()
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        return data
    }
}

/// Watches a single file for both in-place and atomic-rename edits (Zed, VS Code, vim, etc.)
/// by monitoring its parent directory and comparing file bytes against the last known snapshot.
public final class FileWatcher {
    private let path: String
    private let queue: DispatchQueue
    private let onChange: (Data) -> Void
    private var dirSource: DispatchSourceFileSystemObject?
    private var fileSource: DispatchSourceFileSystemObject?
    private var lastKnownData: Data?
    private var pendingWork: DispatchWorkItem?

    public init(path: String, queue: DispatchQueue = .main, onChange: @escaping (Data) -> Void) {
        self.path = URL(fileURLWithPath: path).standardizedFileURL.path
        self.queue = queue
        self.onChange = onChange
        self.lastKnownData = try? Data(contentsOf: URL(fileURLWithPath: self.path))
    }

    deinit {
        stop()
    }

    /// Records bytes written by the app itself so its own saves don't trigger a reload callback.
    public func recordKnownData(_ data: Data) {
        lastKnownData = data
    }

    public func start() {
        stop()
        let url = URL(fileURLWithPath: path)
        let dirPath = url.deletingLastPathComponent().path

        let dirFD = open(dirPath, O_EVTONLY)
        if dirFD >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: dirFD,
                eventMask: [.write, .rename],
                queue: queue
            )
            source.setEventHandler { [weak self] in self?.scheduleCheck() }
            source.setCancelHandler { close(dirFD) }
            source.resume()
            dirSource = source
        }

        attachFileSource()
    }

    public func stop() {
        pendingWork?.cancel()
        pendingWork = nil
        dirSource?.cancel()
        dirSource = nil
        fileSource?.cancel()
        fileSource = nil
    }

    /// Checks disk immediately and invokes `onChange` if file contents differ from `lastKnownData`.
    public func checkNow() {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return }
        guard data != lastKnownData else { return }
        lastKnownData = data
        onChange(data)
    }

    private func attachFileSource() {
        fileSource?.cancel()
        fileSource = nil
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend],
            queue: queue
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let flags = source.data
            if flags.contains(.delete) || flags.contains(.rename) {
                self.attachFileSource()
            }
            self.scheduleCheck()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        fileSource = source
    }

    private func scheduleCheck() {
        pendingWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.fileSource == nil { self.attachFileSource() }
            self.checkNow()
        }
        pendingWork = work
        // Brief coalesce so rapid atomic write + rename emits one clean update.
        queue.asyncAfter(deadline: .now() + 0.08, execute: work)
    }
}
