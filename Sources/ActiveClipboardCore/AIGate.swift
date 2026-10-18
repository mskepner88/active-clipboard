import Foundation

public enum AIAuthorization: Equatable {
    case denied(String)
    case allowed(provider: AIProvider, endpoint: String)
}

public enum NetworkGate {
    /// Default settings never permit a network call. AI stays off until the user opts in and sets an endpoint.
    public static func mayContactNetwork(_ settings: AppSettings) -> Bool {
        if case .allowed = AIActionGuard.authorize(settings: settings, clipIsSensitive: false) {
            return true
        }
        return false
    }
}

public enum AIActionGuard {
    public static func authorize(settings: AppSettings, clipIsSensitive: Bool) -> AIAuthorization {
        if clipIsSensitive {
            return .denied("Sensitive clips are never sent to an AI provider.")
        }
        guard settings.ai.enabled, settings.ai.provider != .off else {
            return .denied("AI is off. Network actions stay disabled until you turn AI on in Settings.")
        }
        let endpoint = settings.ai.endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !endpoint.isEmpty else {
            return .denied("AI is enabled but no endpoint is set, so nothing is sent.")
        }
        return .allowed(provider: settings.ai.provider, endpoint: endpoint)
    }
}
