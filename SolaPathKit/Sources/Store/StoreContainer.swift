import Domain
import Foundation
import SwiftData
import Synchronization

/// Opens the SwiftData store ("Before the first unlock", NFR "Main store").
///
/// The store lives in `Application Support/SolaPath/`, a folder with protection
/// `completeUntilFirstUserAuthentication`. It is included in device backups (the v1 backup, decision A1).
public enum StoreContainer {
    public static let folderName = "SolaPath"
    public static let storeName = "SolaPath.store"
    static let sentinelName = "unlocked.sentinel"

    public static func defaultDirectory() -> URL {
        URL.applicationSupportDirectory.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Creates the folder and the sentinel file. Call once the data is known to be readable.
    public static func prepareDirectory(_ dir: URL = defaultDirectory()) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        #if os(iOS)
        try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                             ofItemAtPath: dir.path)
        #endif
        let sentinel = dir.appending(path: sentinelName)
        if !fm.fileExists(atPath: sentinel.path) {
            try Data("ok".utf8).write(to: sentinel, options: [.completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// `false` before the first unlock after a reboot: the sentinel exists but can't be read.
    /// (`isProtectedDataAvailable` isn't used, because it turns false every time the phone locks.)
    public static func isReadable(_ dir: URL = defaultDirectory()) -> Bool {
        let sentinel = dir.appending(path: sentinelName)
        guard FileManager.default.fileExists(atPath: sentinel.path) else { return true }  // first launch
        return (try? Data(contentsOf: sentinel)) != nil
    }

    public static func open(directory: URL = defaultDirectory()) throws -> ModelContainer {
        try prepareDirectory(directory)
        let config = ModelConfiguration(schema: Schema(versionedSchema: SchemaV1.self),
                                        url: directory.appending(path: storeName),
                                        cloudKitDatabase: .none)
        return try ModelContainer(for: Schema(versionedSchema: SchemaV1.self),
                                  migrationPlan: SolaPathMigrationPlan.self, configurations: config)
    }

    public static func inMemory() throws -> ModelContainer {
        let config = ModelConfiguration(schema: Schema(versionedSchema: SchemaV1.self), isStoredInMemoryOnly: true,
                                        cloudKitDatabase: .none)
        return try ModelContainer(for: Schema(versionedSchema: SchemaV1.self), configurations: config)
    }
}

/// Fans store changes out to every subscriber. (A single `AsyncStream` delivers each value to one
/// consumer only, which review round 2 flagged.)
public final class ChangeHub: Sendable {
    private let state = Mutex<[UUID: AsyncStream<StoreChange>.Continuation]>([:])

    public init() {}

    public func subscribe() -> AsyncStream<StoreChange> {
        let (stream, continuation) = AsyncStream<StoreChange>.makeStream(bufferingPolicy: .bufferingNewest(16))
        let id = UUID()
        state.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            _ = self?.state.withLock { $0.removeValue(forKey: id) }
        }
        return stream
    }

    public func publish(_ change: StoreChange) {
        let continuations = state.withLock { Array($0.values) }
        for c in continuations { c.yield(change) }
    }
}
