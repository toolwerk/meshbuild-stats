import Foundation

// Abbild der JSON-Ausgaben von `meshbuild` (Schemas: `meshbuild schema status-all`,
// `status`, `logs`, `error`). Unbekannte Felder werden ignoriert, fehlende optionale
// Felder älterer Dienste haben Vorgaben, damit eine neue Fassung von meshbuild die App
// nicht bricht.

/// `meshbuild status --all --json`
public struct StatusAll: Codable, Sendable, Equatable {
    public var version: String
    public var hosts: [HostAnswer]

    public init(version: String, hosts: [HostAnswer]) {
        self.version = version
        self.hosts = hosts
    }
}

/// Ein Baurechner hat geantwortet (`queue`) oder nicht (`error`).
public enum HostAnswer: Codable, Sendable, Equatable {
    case queue(name: String, queue: QueueStatus)
    case away(name: String, error: String)

    public var name: String {
        switch self {
        case .queue(let name, _), .away(let name, _): name
        }
    }

    private enum Keys: String, CodingKey { case name, queue, error }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let name = try c.decode(String.self, forKey: .name)
        if let queue = try c.decodeIfPresent(QueueStatus.self, forKey: .queue) {
            self = .queue(name: name, queue: queue)
        } else {
            self = .away(name: name, error: try c.decodeIfPresent(String.self, forKey: .error) ?? "keine Antwort")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .queue(let name, let queue):
            try c.encode(name, forKey: .name)
            try c.encode(queue, forKey: .queue)
        case .away(let name, let error):
            try c.encode(name, forKey: .name)
            try c.encode(error, forKey: .error)
        }
    }
}

/// `meshbuild status --json` und `queue` je Rechner.
public struct QueueStatus: Codable, Sendable, Equatable {
    public struct Slots: Codable, Sendable, Equatable {
        public var total: Int
        public var free: Int
        public init(total: Int, free: Int) {
            self.total = total
            self.free = free
        }
    }

    public var slots: Slots
    public var coresPerJob: Int
    public var load1m: Double
    public var maxLoad: Double
    public var ramFreeGB: Int
    public var minFreeRamGB: Int
    public var shortOfDisk: Bool
    public var drained: Bool
    public var jobs: [JobInfo]
    public var version: String
    public var cpus: Int?
    public var diskFreeGB: Int?

    enum CodingKeys: String, CodingKey {
        case slots, jobs, version, cpus, drained
        case coresPerJob = "cores_per_job"
        case load1m = "load_1m"
        case maxLoad = "max_load"
        case ramFreeGB = "ram_free_gb"
        case minFreeRamGB = "min_free_ram_gb"
        case shortOfDisk = "short_of_disk"
        case diskFreeGB = "disk_free_gb"
    }

    public init(slots: Slots, coresPerJob: Int = 4, load1m: Double = 0, maxLoad: Double = 4,
                ramFreeGB: Int = 7, minFreeRamGB: Int = 3, shortOfDisk: Bool = false,
                drained: Bool = false, jobs: [JobInfo] = [], version: String = "",
                cpus: Int? = nil, diskFreeGB: Int? = nil) {
        self.slots = slots
        self.coresPerJob = coresPerJob
        self.load1m = load1m
        self.maxLoad = maxLoad
        self.ramFreeGB = ramFreeGB
        self.minFreeRamGB = minFreeRamGB
        self.shortOfDisk = shortOfDisk
        self.drained = drained
        self.jobs = jobs
        self.version = version
        self.cpus = cpus
        self.diskFreeGB = diskFreeGB
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        slots = try c.decode(Slots.self, forKey: .slots)
        coresPerJob = try c.decodeIfPresent(Int.self, forKey: .coresPerJob) ?? 0
        load1m = try c.decodeIfPresent(Double.self, forKey: .load1m) ?? 0
        maxLoad = try c.decodeIfPresent(Double.self, forKey: .maxLoad) ?? 0
        ramFreeGB = try c.decodeIfPresent(Int.self, forKey: .ramFreeGB) ?? 0
        minFreeRamGB = try c.decodeIfPresent(Int.self, forKey: .minFreeRamGB) ?? 0
        shortOfDisk = try c.decodeIfPresent(Bool.self, forKey: .shortOfDisk) ?? false
        drained = try c.decodeIfPresent(Bool.self, forKey: .drained) ?? false
        jobs = try c.decodeIfPresent([JobInfo].self, forKey: .jobs) ?? []
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? ""
        cpus = try c.decodeIfPresent(Int.self, forKey: .cpus)
        diskFreeGB = try c.decodeIfPresent(Int.self, forKey: .diskFreeGB)
    }
}

public enum JobState: String, Codable, Sendable, Equatable {
    case queued, running, done
}

public struct JobUsage: Codable, Sendable, Equatable {
    public var cpuMs: UInt64
    public var ramBytes: UInt64
    enum CodingKeys: String, CodingKey {
        case cpuMs = "cpu_ms"
        case ramBytes = "ram_bytes"
    }
}

/// Ein eigener Auftrag, wie ein Dienst ihn meldet. Aufträge anderer Personen nennt kein
/// Dienst.
public struct JobInfo: Codable, Sendable, Equatable {
    public var job: String
    public var label: String
    public var project: String
    public var state: JobState
    public var waiting: String?
    public var exit: Int?
    public var dir: String?
    public var secs: Int?
    public var usage: JobUsage?

    public init(job: String, label: String, project: String, state: JobState,
                waiting: String? = nil, exit: Int? = nil, dir: String? = nil,
                secs: Int? = nil, usage: JobUsage? = nil) {
        self.job = job
        self.label = label
        self.project = project
        self.state = state
        self.waiting = waiting
        self.exit = exit
        self.dir = dir
        self.secs = secs
        self.usage = usage
    }

    /// Eingangszeit aus der Kennung (`1796592417-00002`: Unix-Sekunden vorn).
    public var arrival: Date? {
        guard let head = job.split(separator: "-").first, let secs = TimeInterval(head),
              secs > 1_500_000_000 else { return nil }
        return Date(timeIntervalSince1970: secs)
    }
}

/// `meshbuild logs <id> --json`
public struct LogsOutput: Codable, Sendable, Equatable {
    public var info: JobInfo
    public var host: String?
    public var output: String

    public init(info: JobInfo, host: String?, output: String) {
        self.info = info
        self.host = host
        self.output = output
    }
}

/// `{"origin":"meshbuild","error":"…"}` bei Exit-Code 125.
public struct MeshFailure: Codable, Sendable, Equatable {
    public var origin: String
    public var error: String
}

/// Ein Eintrag aus `~/.meshbuild/detached/*.json`.
public struct DetachedNote: Codable, Sendable, Equatable, Hashable {
    public var host: String
    public var job: String
    public var label: String
    public var since: Int

    public init(host: String, job: String, label: String, since: Int) {
        self.host = host
        self.job = job
        self.label = label
        self.since = since
    }

    public var id: String { "\(host):\(job)" }
}

public enum MeshJSON {
    public static func statusAll(_ data: Data) throws -> StatusAll {
        try JSONDecoder().decode(StatusAll.self, from: data)
    }

    public static func queue(_ data: Data) throws -> QueueStatus {
        try JSONDecoder().decode(QueueStatus.self, from: data)
    }

    public static func logs(_ data: Data) throws -> LogsOutput {
        try JSONDecoder().decode(LogsOutput.self, from: data)
    }

    public static func detached(_ data: Data) -> DetachedNote? {
        try? JSONDecoder().decode(DetachedNote.self, from: data)
    }

    /// Fehlertext aus stdout oder stderr: JSON-Fehler, sonst die letzte nicht leere Zeile.
    public static func failure(stdout: Data, stderr: Data) -> String? {
        for data in [stdout, stderr] {
            if let failure = try? JSONDecoder().decode(MeshFailure.self, from: data) {
                return failure.error
            }
        }
        let text = String(decoding: stderr.isEmpty ? stdout : stderr, as: UTF8.self)
        return text.split(whereSeparator: \.isNewline).last.map { SafeText.printable(String($0)) }
    }
}

public enum SafeText {
    /// Text von einem Rechner: ohne Steuerzeichen, außer Zeilenumbruch und Tab.
    public static func printable(_ text: String, keepLines: Bool = false) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.compactMap { scalar in
            if keepLines, scalar == "\n" || scalar == "\t" { return scalar }
            if CharacterSet.controlCharacters.contains(scalar) { return keepLines ? nil : " " }
            return scalar
        }))
    }

    /// Log-Ausgabe: zusätzlich ANSI-Farbsequenzen entfernen.
    public static func log(_ text: String) -> String {
        let stripped = text.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]", with: "", options: .regularExpression)
        return printable(stripped.replacingOccurrences(of: "\r\n", with: "\n"), keepLines: true)
    }
}
