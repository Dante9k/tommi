import Foundation

/// Uses the same persisted choices and system fallback as the Windows app.
public enum AppLanguage: String, CaseIterable, Codable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-CN"

    public init(preference: String?) {
        self = preference.flatMap(Self.init(rawValue:)) ?? .system
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        self.init(preference: try? value.decode(String.self))
    }

    public func resolved(preferredLanguages: [String]) -> AppLanguage {
        guard self == .system else { return self }
        let language = preferredLanguages.first?.split(whereSeparator: { $0 == "-" || $0 == "_" }).first?.lowercased()
        return language == "zh" ? .simplifiedChinese : .english
    }

    public func text(_ english: String, _ chinese: String, preferredLanguages: [String]) -> String {
        resolved(preferredLanguages: preferredLanguages) == .simplifiedChinese ? chinese : english
    }
}
