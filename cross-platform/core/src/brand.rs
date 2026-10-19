/// Brand strings. The display name is "Skeptacular Apps". Slugs and URLs use `skeptacularapps`.
pub struct Brand;

impl Brand {
    pub const DISPLAY_NAME: &'static str = "Skeptacular Apps";
    /// The only tip link. Change this one value to retarget it.
    pub const TIP_URL: &'static str = "https://skeptacularapps.com/tip";
    /// Cross-promo for Token Usage Monitor.
    pub const ALSO_FROM_URL: &'static str = "https://github.com/mskepner88/token-usage-monitor";
    pub const TIP_MENU_TITLE: &'static str = "Leave a tip";
    pub const ALSO_FROM_MENU_TITLE: &'static str = "Also from Skeptacular Apps";
    pub const BUNDLE_IDENTIFIER: &'static str = "com.skeptacularapps.ActiveClipboard";
    pub const HOMEBREW_TAP: &'static str = "skeptacularapps/tap";
    pub const NUDGE_MESSAGE: &'static str =
        "Active Clipboard is free. If it has saved you some time, a tip keeps it that way.";
    pub const NUDGE_BUY: &'static str = "Leave a tip";
    pub const NUDGE_DISMISS: &'static str = "Not now";
    pub const PASTE_THRESHOLD: i64 = 100;
    pub const DAY_THRESHOLD: i64 = 14;
    pub const DAY_LENGTH_SECS: i64 = 86_400;
}
