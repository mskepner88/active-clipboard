package com.skeptacularapps.activeclipboard.snippets.core

import kotlinx.serialization.Serializable

/** Same field names as `Snippet` in ActiveClipboardCore. */
@Serializable
data class Snippet(
    val id: String,
    val title: String,
    val body: String,
    val tags: List<String> = emptyList(),
    val notes: String = "",
    val createdAt: String,
    val updatedAt: String,
    val filename: String,
)

@Serializable
data class PackItem(
    val id: String,
    val title: String,
    val body: String,
    val sourceApp: String? = null,
    val capturedAt: String? = null,
    val section: String? = null,
)

@Serializable
data class ContextPack(
    val id: String,
    val title: String,
    val template: String,
    val items: List<PackItem> = emptyList(),
    val notes: String = "",
    val createdAt: String,
    val updatedAt: String,
)

@Serializable
data class StoredLibrary(
    val snippets: List<Snippet> = emptyList(),
    val secretIDs: List<String> = emptyList(),
    val packs: List<ContextPack> = emptyList(),
    val successfulInsertCount: Int = 0,
    val firstLaunchAt: String? = null,
    val coffeeNudgeDismissedForever: Boolean = false,
    val didSeed: Boolean = false,
)

@Serializable
data class ExchangeDocument(
    val format: String,
    val version: Int,
    val snippets: List<Snippet> = emptyList(),
    val secretIDs: List<String> = emptyList(),
    val packs: List<ContextPack> = emptyList(),
    val markdownFiles: Map<String, String> = emptyMap(),
)

data class PastedSnippetDraft(
    val snippet: Snippet,
    val flaggedSecret: Boolean,
)

object KeyboardPolicy {
    const val requestsOpenAccess = false
    const val usesNetwork = false
    const val packageName = "com.skeptacularapps.activeclipboard.snippets"
    const val libraryFileName = "library.json"
    const val exchangeFormat = "active-clipboard-snippets"
    const val exchangeVersion = 1
    const val mask = "••••••••"
}

object HandoffSection {
    val order = listOf(
        "requester" to "Requester",
        "outcome" to "Desired outcome",
        "sources" to "Sources",
        "acceptanceCriteria" to "Acceptance criteria",
        "boundaries" to "Boundaries",
        "blockerRule" to "Blocker rule",
        "receipts" to "Receipts",
    )

    fun heading(raw: String): String = order.firstOrNull { it.first == raw }?.second ?: raw
}

object PackTemplate {
    const val plainBundle = "plainBundle"
    const val handoffTaskRecord = "handoffTaskRecord"

    fun title(raw: String): String = when (raw) {
        plainBundle -> "Plain bundle"
        handoffTaskRecord -> "Handoff / Task Record"
        else -> raw
    }
}
