use crate::model::{AiProvider, AppSettings};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Authorization {
    Denied(String),
    Allowed {
        provider: AiProvider,
        endpoint: String,
    },
}

/// Default settings never permit a network call. AI stays off until the user opts in and sets an endpoint.
/// The Linux and Windows app still does not send clipboard text. This gate only mirrors the Swift decision.
pub fn may_contact_network(settings: &AppSettings) -> bool {
    matches!(authorize(settings, false), Authorization::Allowed { .. })
}

pub fn authorize(settings: &AppSettings, clip_is_sensitive: bool) -> Authorization {
    if clip_is_sensitive {
        return Authorization::Denied(
            "Sensitive clips are never sent to an AI provider.".to_string(),
        );
    }
    if !settings.ai.enabled || settings.ai.provider == AiProvider::Off {
        return Authorization::Denied(
            "AI is off. Network actions stay disabled until you turn AI on in Settings."
                .to_string(),
        );
    }
    let endpoint = settings.ai.endpoint.trim();
    if endpoint.is_empty() {
        return Authorization::Denied(
            "AI is enabled but no endpoint is set, so nothing is sent.".to_string(),
        );
    }
    Authorization::Allowed {
        provider: settings.ai.provider,
        endpoint: endpoint.to_string(),
    }
}
