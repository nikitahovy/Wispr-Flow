import Foundation

/// Runtime configuration: the Groq API key plus model/HUD preferences.
public struct Config: Sendable, Equatable {
    public var groqApiKey: String
    public var sttModel: String
    public var cleanupModel: String
    public var hudSide: HUDSide

    public enum HUDSide: String, Sendable { case left, right }

    public static let defaultSTTModel = "whisper-large-v3-turbo"
    public static let defaultCleanupModel = "llama-3.3-70b-versatile"

    public init(groqApiKey: String,
                sttModel: String = Config.defaultSTTModel,
                cleanupModel: String = Config.defaultCleanupModel,
                hudSide: HUDSide = .right) {
        self.groqApiKey = groqApiKey
        self.sttModel = sttModel
        self.cleanupModel = cleanupModel
        self.hudSide = hudSide
    }
}

public enum ConfigError: Error, Equatable {
    case missingAPIKey
}

extension Config {
    /// Resolve config from an environment dict (takes precedence) then an optional
    /// JSON file payload. Pure & testable — no real filesystem or environment access.
    public static func resolve(env: [String: String], fileJSON: Data?) throws -> Config {
        var key = env["GROQ_API_KEY"].flatMap { $0.isEmpty ? nil : $0 }
        var stt = defaultSTTModel
        var cleanup = defaultCleanupModel
        var side = HUDSide.right

        if let data = fileJSON,
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if key == nil, let k = obj["groqApiKey"] as? String, !k.isEmpty { key = k }
            if let s = obj["sttModel"] as? String, !s.isEmpty { stt = s }
            if let c = obj["cleanupModel"] as? String, !c.isEmpty { cleanup = c }
            if let h = obj["hudSide"] as? String, let parsed = HUDSide(rawValue: h) { side = parsed }
        }

        guard let resolvedKey = key, !resolvedKey.isEmpty else {
            throw ConfigError.missingAPIKey
        }
        return Config(groqApiKey: resolvedKey, sttModel: stt, cleanupModel: cleanup, hudSide: side)
    }

    /// Load from the real environment and `~/.wisprflow/config.json`.
    public static func load() throws -> Config {
        let env = ProcessInfo.processInfo.environment
        let path = ("~/.wisprflow/config.json" as NSString).expandingTildeInPath
        let data = FileManager.default.contents(atPath: path)
        return try resolve(env: env, fileJSON: data)
    }
}
