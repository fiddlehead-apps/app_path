import os

/// `os.Logger` categories. Coordinates are logged only at debug level, with `.private` privacy.
public enum Log {
    public static let subsystem = "eu.fiddlehead.sola.path"
    public static let capture = Logger(subsystem: subsystem, category: "capture")
    public static let pipeline = Logger(subsystem: subsystem, category: "pipeline")
    public static let enrichment = Logger(subsystem: subsystem, category: "enrichment")
    public static let ui = Logger(subsystem: subsystem, category: "ui")
}
