import Foundation

/// Forwards errors to the host's `onError` on the main actor and to the log.
struct ErrorReporter: Sendable {
    let report: @Sendable (VersionFloorError) async -> Void

    static let none = ErrorReporter { _ in }
}

/// Owns the persisted record. Writes are serialized by the actor and atomic in `FileStorage`.
actor CacheStore {
    private let storage: any Storage
    private let reporter: ErrorReporter

    init(storage: any Storage, reporter: ErrorReporter) {
        self.storage = storage
        self.reporter = reporter
    }

    /// A missing, unreadable or corrupt record counts as no record.
    func load() async -> CacheRecord? {
        let data: Data?
        do {
            data = try storage.load()
        } catch {
            await reporter.report(.storage("read failed"))
            return nil
        }
        guard let data else { return nil }
        guard let record = try? JSONDecoder().decode(CacheRecord.self, from: data) else {
            await reporter.report(.storage("corrupt record"))
            return nil
        }
        return record
    }

    func save(_ record: CacheRecord) async {
        do {
            try storage.save(try JSONEncoder().encode(record))
        } catch {
            await reporter.report(.storage("write failed"))
        }
    }

    func clear() async {
        do {
            try storage.clear()
        } catch {
            await reporter.report(.storage("delete failed"))
        }
    }
}

/// One JSON file per app key in `Application Support/VersionFloor/`, written atomically.
struct FileStorage: Storage {
    let fileURL: @Sendable () throws -> URL

    init(appKey: String, directory: URL? = nil) {
        let name = String(appKey.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") ? $0 : "_" })
        fileURL = {
            let base = try directory
                ?? FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask,
                    appropriateFor: nil, create: true
                ).appendingPathComponent("VersionFloor", isDirectory: true)
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            return base.appendingPathComponent("\(name).json")
        }
    }

    func load() throws -> Data? {
        let url = try fileURL()
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    func save(_ data: Data) throws {
        try data.write(to: try fileURL(), options: .atomic)
    }

    func clear() throws {
        let url = try fileURL()
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }
}
