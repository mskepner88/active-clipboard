import Foundation

public enum ClipKind: String, Codable, CaseIterable, Equatable, Hashable {
    case sensitive
    case url
    case email
    case phone
    case color
    case json
    case code
    case markdown
    case filePath
    case file
    case image
    case date
    case number
    case plainText

    public var label: String {
        switch self {
        case .sensitive: return "Sensitive"
        case .url: return "URL"
        case .email: return "Email"
        case .phone: return "Phone"
        case .color: return "Color"
        case .json: return "JSON"
        case .code: return "Code"
        case .markdown: return "Markdown"
        case .filePath: return "Path"
        case .file: return "File"
        case .image: return "Image"
        case .date: return "Date"
        case .number: return "Number"
        case .plainText: return "Text"
        }
    }
}

public struct Classification: Codable, Equatable, Hashable {
    public var primary: ClipKind
    public var tags: [ClipKind]
    public var language: String?
    public var colorHex: String?
    public var isSensitive: Bool
    public var secretKind: String?

    public init(
        primary: ClipKind,
        tags: [ClipKind],
        language: String? = nil,
        colorHex: String? = nil,
        isSensitive: Bool = false,
        secretKind: String? = nil
    ) {
        self.primary = primary
        self.tags = tags
        self.language = language
        self.colorHex = colorHex
        self.isSensitive = isSensitive
        self.secretKind = secretKind
    }
}

/// What the pasteboard watcher observed, before privacy and storage decisions.
public struct ClipInput: Equatable {
    public var plainText: String?
    public var html: String?
    public var urlString: String?
    public var hasImage: Bool
    public var filePaths: [String]

    public init(
        plainText: String? = nil,
        html: String? = nil,
        urlString: String? = nil,
        hasImage: Bool = false,
        filePaths: [String] = []
    ) {
        self.plainText = plainText
        self.html = html
        self.urlString = urlString
        self.hasImage = hasImage
        self.filePaths = filePaths
    }
}

public struct ClipDraft: Equatable {
    public var plainText: String?
    public var html: String?
    public var urlString: String?
    public var imageData: Data?
    public var filePaths: [String]
    public var pasteboardTypes: [String]
    public var sourceAppName: String?
    public var sourceBundleID: String?

    public init(
        plainText: String? = nil,
        html: String? = nil,
        urlString: String? = nil,
        imageData: Data? = nil,
        filePaths: [String] = [],
        pasteboardTypes: [String] = [],
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil
    ) {
        self.plainText = plainText
        self.html = html
        self.urlString = urlString
        self.imageData = imageData
        self.filePaths = filePaths
        self.pasteboardTypes = pasteboardTypes
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
    }

    public var input: ClipInput {
        ClipInput(
            plainText: plainText,
            html: html,
            urlString: urlString,
            hasImage: imageData?.isEmpty == false,
            filePaths: filePaths
        )
    }
}

public struct Clip: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var sourceAppName: String?
    public var sourceBundleID: String?
    public var plainText: String?
    public var html: String?
    public var urlString: String?
    public var imageRelativePath: String?
    public var filePaths: [String]
    public var classification: Classification
    public var pinned: Bool
    public var contentHash: String
    public var expiresAt: Date?

    public init(
        id: UUID = UUID(),
        createdAt: Date,
        updatedAt: Date,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        plainText: String? = nil,
        html: String? = nil,
        urlString: String? = nil,
        imageRelativePath: String? = nil,
        filePaths: [String] = [],
        classification: Classification,
        pinned: Bool = false,
        contentHash: String,
        expiresAt: Date? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.plainText = plainText
        self.html = html
        self.urlString = urlString
        self.imageRelativePath = imageRelativePath
        self.filePaths = filePaths
        self.classification = classification
        self.pinned = pinned
        self.contentHash = contentHash
        self.expiresAt = expiresAt
    }

    /// Text shown in the panel. Sensitive clips are masked here; the raw value stays on disk until expiry so it can still be pasted.
    public func maskedPreview(maxCharacters: Int = 240) -> String {
        if classification.isSensitive {
            let masked = PrivacyFilter.mask(plainText ?? urlString ?? "")
            let kind = classification.secretKind.map { " (\($0))" } ?? ""
            return Self.truncate(masked + kind, maxCharacters: maxCharacters)
        }
        if let plainText {
            let trimmed = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return Self.truncate(trimmed, maxCharacters: maxCharacters)
            }
        }
        if let urlString, !urlString.isEmpty {
            return Self.truncate(urlString, maxCharacters: maxCharacters)
        }
        if !filePaths.isEmpty {
            let names = filePaths.map { URL(fileURLWithPath: $0).lastPathComponent }
            return Self.truncate(names.joined(separator: ", "), maxCharacters: maxCharacters)
        }
        if imageRelativePath != nil {
            return "Image"
        }
        return ""
    }

    public var searchBlob: String {
        var parts: [String] = [classification.primary.rawValue, classification.primary.label]
        parts.append(contentsOf: classification.tags.map(\.label))
        if let language = classification.language {
            parts.append(language)
        }
        if let colorHex = classification.colorHex {
            parts.append(colorHex)
        }
        if let sourceAppName {
            parts.append(sourceAppName)
        }
        if let sourceBundleID {
            parts.append(sourceBundleID)
        }
        if classification.isSensitive {
            parts.append("sensitive")
            if let secretKind = classification.secretKind {
                parts.append(secretKind)
            }
            parts.append(PrivacyFilter.mask(plainText ?? ""))
        } else {
            if let plainText {
                parts.append(plainText)
            }
            if let urlString {
                parts.append(urlString)
            }
            parts.append(contentsOf: filePaths)
        }
        return parts.joined(separator: "\n")
    }

    public var menuTitle: String {
        let preview = maskedPreview(maxCharacters: 80).replacingOccurrences(of: "\n", with: " ")
        if preview.isEmpty {
            return classification.primary.label
        }
        return preview
    }

    private static func truncate(_ text: String, maxCharacters: Int) -> String {
        if text.count <= maxCharacters {
            return text
        }
        let end = text.index(text.startIndex, offsetBy: max(0, maxCharacters - 1))
        return String(text[..<end]) + "…"
    }
}

public struct Snippet: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var title: String
    public var body: String
    public var tags: [String]
    public var notes: String
    public var createdAt: Date
    public var updatedAt: Date
    public var filename: String

    public init(
        id: UUID = UUID(),
        title: String,
        body: String,
        tags: [String] = [],
        notes: String = "",
        createdAt: Date,
        updatedAt: Date,
        filename: String
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.tags = tags
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.filename = filename
    }
}

public enum SnippetPromotion: Equatable {
    case refusedSensitive
    case snippet(Snippet)
}

public enum HandoffSection: String, Codable, CaseIterable, Equatable, Hashable {
    case requester
    case outcome
    case sources
    case acceptanceCriteria
    case boundaries
    case blockerRule
    case receipts

    public var heading: String {
        switch self {
        case .requester: return "Requester"
        case .outcome: return "Desired outcome"
        case .sources: return "Sources"
        case .acceptanceCriteria: return "Acceptance criteria"
        case .boundaries: return "Boundaries"
        case .blockerRule: return "Blocker rule"
        case .receipts: return "Receipts"
        }
    }
}

public enum PackTemplate: String, Codable, CaseIterable, Equatable, Hashable {
    case plainBundle
    case handoffTaskRecord

    public var title: String {
        switch self {
        case .plainBundle: return "Plain bundle"
        case .handoffTaskRecord: return "Handoff / Task Record"
        }
    }
}

public struct PackItem: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var title: String
    public var body: String
    public var sourceApp: String?
    public var capturedAt: Date?
    public var section: HandoffSection?

    public init(
        id: UUID = UUID(),
        title: String,
        body: String,
        sourceApp: String? = nil,
        capturedAt: Date? = nil,
        section: HandoffSection? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.sourceApp = sourceApp
        self.capturedAt = capturedAt
        self.section = section
    }
}

public struct ContextPack: Codable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var title: String
    public var template: PackTemplate
    public var items: [PackItem]
    public var notes: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        template: PackTemplate,
        items: [PackItem],
        notes: String = "",
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.title = title
        self.template = template
        self.items = items
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum PasteboardMarkers {
    public static let concealed = "org.nspasteboard.ConcealedType"
    public static let transient = "org.nspasteboard.TransientType"
    public static let autoGenerated = "org.nspasteboard.AutoGeneratedType"
    public static let all = [concealed, transient, autoGenerated]
}

/// Carbon modifier bits used by `RegisterEventHotKey`.
public enum CarbonModifiers {
    public static let command: UInt32 = 256
    public static let shift: UInt32 = 512
    public static let option: UInt32 = 2048
    public static let control: UInt32 = 4096
}

public enum CarbonKeyCode {
    public static let ansiV: UInt32 = 9
    public static let space: UInt32 = 49
}

public struct HotkeyConfig: Codable, Equatable, Hashable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32
    public var display: String

    public init(keyCode: UInt32, carbonModifiers: UInt32, display: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.display = display
    }

    public static let ctrlShiftSpace = HotkeyConfig(
        keyCode: CarbonKeyCode.space,
        carbonModifiers: CarbonModifiers.control | CarbonModifiers.shift,
        display: "⌃⇧Space"
    )
}

public struct PrivacyPolicy: Codable, Equatable, Hashable {
    public var deniedBundleIDs: [String]
    public var deniedAppNames: [String]
    /// How long a detected secret stays in history. Default is two minutes.
    public var sensitiveTTL: TimeInterval

    public init(deniedBundleIDs: [String], deniedAppNames: [String], sensitiveTTL: TimeInterval) {
        self.deniedBundleIDs = deniedBundleIDs
        self.deniedAppNames = deniedAppNames
        self.sensitiveTTL = sensitiveTTL
    }

    public static let `default` = PrivacyPolicy(
        deniedBundleIDs: [
            "com.1password.1password",
            "com.agilebits.onepassword7",
            "com.bitwarden.desktop",
            "com.apple.keychainaccess",
            "com.lastpass.LastPass",
            "com.lastpass.lastpassmacdesktop",
            "com.dashlane.DashlanePhone.Dashlane",
            "com.dashlane.dashlanephonefinal",
        ],
        deniedAppNames: [
            "1Password",
            "Bitwarden",
            "Keychain Access",
            "LastPass",
            "Dashlane",
        ],
        sensitiveTTL: 120
    )
}

public enum AIProvider: String, Codable, CaseIterable, Equatable, Hashable {
    case off
    case ollama
    case openAICompatible
}

public struct AISettings: Codable, Equatable, Hashable {
    public var enabled: Bool
    public var provider: AIProvider
    /// Endpoint only. API keys are never written to this file.
    public var endpoint: String
    public var model: String

    public init(enabled: Bool, provider: AIProvider, endpoint: String, model: String) {
        self.enabled = enabled
        self.provider = provider
        self.endpoint = endpoint
        self.model = model
    }

    public static let off = AISettings(enabled: false, provider: .off, endpoint: "", model: "")
}

public struct AppSettings: Codable, Equatable, Hashable {
    public var hotkey: HotkeyConfig
    public var retentionCount: Int
    public var retentionDays: Int
    public var privacy: PrivacyPolicy
    public var launchAtLogin: Bool
    public var restoreClipboardAfterPaste: Bool
    public var ai: AISettings
    /// Recorded the first time this build launches. The tip nudge's 14-day clock starts here.
    public var firstLaunchAt: Date?
    /// User-confirmed pastes of a clip, snippet, or pack.
    public var successfulPasteCount: Int
    /// Set when the tip nudge is answered. It is never shown again.
    public var tipNudgeDismissedForever: Bool

    public init(
        hotkey: HotkeyConfig = .ctrlShiftSpace,
        retentionCount: Int = 500,
        retentionDays: Int = 30,
        privacy: PrivacyPolicy = .default,
        launchAtLogin: Bool = false,
        restoreClipboardAfterPaste: Bool = true,
        ai: AISettings = .off,
        firstLaunchAt: Date? = nil,
        successfulPasteCount: Int = 0,
        tipNudgeDismissedForever: Bool = false
    ) {
        self.hotkey = hotkey
        self.retentionCount = retentionCount
        self.retentionDays = retentionDays
        self.privacy = privacy
        self.launchAtLogin = launchAtLogin
        self.restoreClipboardAfterPaste = restoreClipboardAfterPaste
        self.ai = ai
        self.firstLaunchAt = firstLaunchAt
        self.successfulPasteCount = successfulPasteCount
        self.tipNudgeDismissedForever = tipNudgeDismissedForever
    }

    public static let `default` = AppSettings()

    private enum CodingKeys: String, CodingKey {
        case hotkey
        case retentionCount
        case retentionDays
        case privacy
        case launchAtLogin
        case restoreClipboardAfterPaste
        case ai
        case firstLaunchAt
        case successfulPasteCount
        case tipNudgeDismissedForever
        /// Previous name of `tipNudgeDismissedForever`. Read on decode only.
        case coffeeNudgeDismissedForever
    }

    /// Missing nudge keys keep their defaults so settings written before this version still load.
    /// A file that only has `coffeeNudgeDismissedForever` is accepted; encode writes the new key.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        hotkey = try container.decode(HotkeyConfig.self, forKey: .hotkey)
        retentionCount = try container.decode(Int.self, forKey: .retentionCount)
        retentionDays = try container.decode(Int.self, forKey: .retentionDays)
        privacy = try container.decode(PrivacyPolicy.self, forKey: .privacy)
        launchAtLogin = try container.decode(Bool.self, forKey: .launchAtLogin)
        restoreClipboardAfterPaste = try container.decode(Bool.self, forKey: .restoreClipboardAfterPaste)
        ai = try container.decode(AISettings.self, forKey: .ai)
        firstLaunchAt = try container.decodeIfPresent(Date.self, forKey: .firstLaunchAt)
        successfulPasteCount = try container.decodeIfPresent(Int.self, forKey: .successfulPasteCount) ?? 0
        if let current = try container.decodeIfPresent(Bool.self, forKey: .tipNudgeDismissedForever) {
            tipNudgeDismissedForever = current
        } else {
            tipNudgeDismissedForever = try container.decodeIfPresent(Bool.self, forKey: .coffeeNudgeDismissedForever) ?? false
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(hotkey, forKey: .hotkey)
        try container.encode(retentionCount, forKey: .retentionCount)
        try container.encode(retentionDays, forKey: .retentionDays)
        try container.encode(privacy, forKey: .privacy)
        try container.encode(launchAtLogin, forKey: .launchAtLogin)
        try container.encode(restoreClipboardAfterPaste, forKey: .restoreClipboardAfterPaste)
        try container.encode(ai, forKey: .ai)
        try container.encodeIfPresent(firstLaunchAt, forKey: .firstLaunchAt)
        try container.encode(successfulPasteCount, forKey: .successfulPasteCount)
        try container.encode(tipNudgeDismissedForever, forKey: .tipNudgeDismissedForever)
    }
}

public enum SupportPaths {
    public static let folderName = "ActiveClipboard"

    public static func defaultRoot(home: URL) -> URL {
        #if os(macOS)
        return home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
        #else
        return home
            .appendingPathComponent(".local", isDirectory: true)
            .appendingPathComponent("share", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
        #endif
    }
}
