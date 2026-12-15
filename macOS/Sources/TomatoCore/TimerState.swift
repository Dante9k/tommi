import Foundation

public struct TimerState: Codable, Equatable {
    public var duration = 25 * 60
    public var deadline: Date?
    public var x: Double?
    public var y: Double?
    public var wheelSound = true
    public var completionSound = true
    public var effectsSound = true
    public var haptics = true
    public var launchAtLogin = true
    public var loginItemInitialized = false
    public var language: AppLanguage = .system
    public init() {}

    public func remaining(at now: Date = Date()) -> Int {
        guard let deadline else { return duration }
        return max(0, Int(ceil(deadline.timeIntervalSince(now))))
    }

    public mutating func start(at now: Date = Date()) {
        duration = min(86399, max(1, duration))
        deadline = now.addingTimeInterval(Double(duration))
    }

    public mutating func cancel() { deadline = nil }

    // Missing fields keep their defaults so later versions can extend this file safely.
    enum CodingKeys: String, CodingKey {
        case duration, deadline, x, y, wheelSound, completionSound, effectsSound, haptics
        case launchAtLogin, loginItemInitialized, language
    }
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        duration = min(86399, max(1, try c.decodeIfPresent(Int.self, forKey: .duration) ?? duration))
        deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        x = try c.decodeIfPresent(Double.self, forKey: .x)
        y = try c.decodeIfPresent(Double.self, forKey: .y)
        if let x, !x.isFinite || abs(x) > 1_000_000 { self.x = nil }
        if let y, !y.isFinite || abs(y) > 1_000_000 { self.y = nil }
        wheelSound = try c.decodeIfPresent(Bool.self, forKey: .wheelSound) ?? wheelSound
        completionSound = try c.decodeIfPresent(Bool.self, forKey: .completionSound) ?? completionSound
        effectsSound = try c.decodeIfPresent(Bool.self, forKey: .effectsSound) ?? effectsSound
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? haptics
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? launchAtLogin
        loginItemInitialized = try c.decodeIfPresent(Bool.self, forKey: .loginItemInitialized) ?? loginItemInitialized
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
    }
}

public final class StateStore {
    public let url: URL
    public init(url: URL) { self.url = url }
    public func load() throws -> TimerState {
        guard FileManager.default.fileExists(atPath: url.path) else { return TimerState() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            // New files retain subsecond precision; still accept the ISO dates saved
            // by earlier versions (and fractional ISO dates from migration tools).
            if let seconds = try? value.decode(Double.self) {
                guard seconds.isFinite, seconds >= Date.distantPast.timeIntervalSince1970,
                      seconds <= Date.distantFuture.timeIntervalSince1970 else {
                    throw DecodingError.dataCorruptedError(in: value, debugDescription: "Deadline is out of range")
                }
                return Date(timeIntervalSince1970: seconds)
            }
            let text = try value.decode(String.self)
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions.insert(.withFractionalSeconds)
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: value, debugDescription: "Invalid deadline")
        }
        return try decoder.decode(TimerState.self, from: Data(contentsOf: url))
    }
    public func save(_ state: TimerState) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(state).write(to: url, options: .atomic)
    }
}
