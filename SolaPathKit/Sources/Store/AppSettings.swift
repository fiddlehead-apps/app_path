import Domain
import Foundation

/// Settings in `UserDefaults` (not synced, "Settings").
public final class AppSettings: @unchecked Sendable {
    // UserDefaults is thread-safe; the class only forwards to it.
    let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.notifyWeeklyRecap: true, Key.notifyNewCity: true, Key.notifyFriend: true, Key.businessNames: true,
        ])
    }

    enum Key {
        static let notifyWeeklyRecap = "notify.weeklyRecap"
        static let notifyNewCity = "notify.newCity"
        static let notifyFriend = "notify.friend"
        static let businessNames = "businessNames"
        static let onboardingCompleted = "onboardingCompleted"
    }

    public var notifyWeeklyRecap: Bool {
        get { defaults.bool(forKey: Key.notifyWeeklyRecap) }
        set { defaults.set(newValue, forKey: Key.notifyWeeklyRecap) }
    }

    public var notifyNewCity: Bool {
        get { defaults.bool(forKey: Key.notifyNewCity) }
        set { defaults.set(newValue, forKey: Key.notifyNewCity) }
    }

    public var notifyFriend: Bool {
        get { defaults.bool(forKey: Key.notifyFriend) }
        set { defaults.set(newValue, forKey: Key.notifyFriend) }
    }

    /// Look up business names with MapKit's points-of-interest search.
    public var businessNames: Bool {
        get { defaults.bool(forKey: Key.businessNames) }
        set { defaults.set(newValue, forKey: Key.businessNames) }
    }

    public var onboardingCompleted: Bool {
        get { defaults.bool(forKey: Key.onboardingCompleted) }
        set { defaults.set(newValue, forKey: Key.onboardingCompleted) }
    }
}

/// Settings that Capture needs before the first unlock. Stored in `capture-config.json` with no file
/// protection; it holds no location data and is excluded from backup.
public struct CaptureConfig: Codable, Sendable, Hashable {
    public var recordingPaused: Bool
    public var samplingPolicy: TripSamplingPolicy

    public init(recordingPaused: Bool = false, samplingPolicy: TripSamplingPolicy = .none) {
        self.recordingPaused = recordingPaused
        self.samplingPolicy = samplingPolicy
    }

    public static let fileName = "capture-config.json"

    public static func url(in dir: URL) -> URL { dir.appending(path: fileName) }

    public static func load(from dir: URL) -> CaptureConfig {
        guard let data = try? Data(contentsOf: url(in: dir)),
              let config = try? JSONDecoder().decode(CaptureConfig.self, from: data) else { return CaptureConfig() }
        return config
    }

    public func save(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var url = Self.url(in: dir)
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .noFileProtection])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
}

/// Where the unprotected files live (`prebuffer.jsonl`, `capture-config.json`).
public enum UnprotectedFiles {
    public static func directory() -> URL {
        URL.applicationSupportDirectory.appending(path: "SolaPathUnprotected", directoryHint: .isDirectory)
    }
}
