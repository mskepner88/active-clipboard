package com.skeptacularapps.activeclipboard.snippets.core

import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.decodeFromJsonElement
import kotlinx.serialization.json.jsonPrimitive
import java.time.Instant
import java.time.temporal.ChronoUnit

object TipJarNudge {
    const val pasteThreshold = 100
    const val dayThreshold = 14
    const val dayLengthMillis = 86_400_000L
    const val message = "Active Clipboard is free. If it's saved you some time, a tip keeps it that way."
    const val tipButtonTitle = "Leave a tip"
    const val dismissButtonTitle = "Not now"

    fun isEligible(
        successfulInsertCount: Int,
        firstLaunchAt: Instant?,
        now: Instant,
        dismissedForever: Boolean,
    ): Boolean {
        if (dismissedForever) return false
        if (successfulInsertCount >= pasteThreshold) return true
        val start = firstLaunchAt ?: return false
        return now.toEpochMilli() - start.toEpochMilli() >= dayThreshold.toLong() * dayLengthMillis
    }
}

object LibraryJson {
    val json = Json {
        prettyPrint = true
        encodeDefaults = true
        explicitNulls = false
        ignoreUnknownKeys = true
    }
}

class ExchangeException(message: String) : Exception(message)

object SnippetPreview {
    fun showsMask(body: String, flaggedSecret: Boolean): Boolean {
        if (flaggedSecret) return true
        return SecretMask.detect(body).isNotEmpty()
    }

    fun subtitle(body: String, flaggedSecret: Boolean, maxCharacters: Int = 80): String {
        if (showsMask(body, flaggedSecret)) return KeyboardPolicy.mask
        val line = body.trim().lineSequence().firstOrNull().orEmpty().trim()
        return truncate(line, maxCharacters)
    }

    fun searchText(snippet: Snippet, flaggedSecret: Boolean): String {
        val parts = mutableListOf(snippet.title, snippet.notes)
        parts += snippet.tags
        if (showsMask(snippet.body, flaggedSecret)) parts += "secret" else parts += snippet.body
        return parts.joinToString("\n")
    }

    fun packShowsMask(pack: ContextPack): Boolean {
        return pack.items.any { showsMask(it.body, false) || showsMask(it.title, false) }
    }

    fun packSubtitle(pack: ContextPack, maxCharacters: Int = 80): String {
        if (packShowsMask(pack)) return KeyboardPolicy.mask
        val rendered = pack.items.firstOrNull()?.body ?: pack.notes
        return subtitle(rendered, false, maxCharacters)
    }

    private fun truncate(text: String, maxCharacters: Int): String {
        if (text.length <= maxCharacters) return text
        return text.take((maxCharacters - 1).coerceAtLeast(0)) + "…"
    }
}

object SnippetDrafting {
    fun parseTags(text: String): List<String> =
        text.split(',').map { it.trim() }.filter { it.isNotEmpty() }

    fun normalizedTitle(title: String, body: String): String {
        var cleaned = title.trim()
        if (cleaned.isEmpty()) {
            cleaned = body.lineSequence().firstOrNull().orEmpty().trim()
        }
        if (cleaned.length > 60) cleaned = cleaned.take(60).trim()
        return cleaned.ifEmpty { "Snippet" }
    }

    fun shouldFlag(body: String, userFlag: Boolean): Boolean =
        userFlag || SecretMask.detect(body).isNotEmpty()

    fun make(
        title: String,
        body: String,
        tags: List<String> = emptyList(),
        notes: String = "",
        userFlag: Boolean = false,
        now: String,
        id: String = freshID(),
    ): PastedSnippetDraft {
        val cleaned = normalizedTitle(title, body)
        val snippet = Snippet(
            id = id,
            title = cleaned,
            body = body,
            tags = tags,
            notes = notes,
            createdAt = now,
            updatedAt = now,
            filename = SnippetText.filename(cleaned, id),
        )
        return PastedSnippetDraft(snippet, shouldFlag(body, userFlag))
    }

    fun edited(
        existing: Snippet,
        title: String,
        body: String,
        tags: List<String>,
        notes: String,
        userFlag: Boolean,
        now: String,
    ): PastedSnippetDraft {
        val cleaned = normalizedTitle(title, body)
        val snippet = existing.copy(
            title = cleaned,
            body = body,
            tags = tags,
            notes = notes,
            updatedAt = now,
            filename = SnippetText.filename(cleaned, existing.id),
        )
        return PastedSnippetDraft(snippet, shouldFlag(body, userFlag))
    }

    fun fromPaste(pasted: String, now: String): PastedSnippetDraft? {
        val body = pasted.replace("\r\n", "\n").replace("\r", "\n")
        if (body.isBlank()) return null
        return make(title = "", body = body, userFlag = false, now = now)
    }
}

object LibrarySeed {
    fun sample(now: String, id: String = freshID()): Snippet {
        val title = "Task handoff"
        val body = "Requester: {{requester}}\nDesired outcome: {{outcome}}\n\nClipboard context:\n{{clipboard}}\n\nDate: {{date}}\n"
        return Snippet(
            id = id,
            title = title,
            body = body,
            tags = listOf("handoff", "prompt"),
            notes = "Use when carrying a task between AI tools. Fill the variables, then paste.",
            createdAt = now,
            updatedAt = now,
            filename = SnippetText.filename(title, id),
        )
    }
}

object LibraryEditing {
    fun sortedIDs(ids: List<String>): List<String> {
        val seen = linkedSetOf<String>()
        return ids.sortedBy { it.uppercase() }.filter { seen.add(it.uppercase()) }
    }

    fun sortedSnippets(snippets: List<Snippet>): List<Snippet> =
        snippets.sortedWith(compareByDescending<Snippet> { it.updatedAt }.thenBy { it.title.lowercase() })

    fun sortedPacks(packs: List<ContextPack>): List<ContextPack> =
        packs.sortedWith(compareByDescending<ContextPack> { it.updatedAt }.thenBy { it.title.lowercase() })

    fun isFlagged(library: StoredLibrary, id: String): Boolean =
        library.secretIDs.any { sameID(it, id) }

    fun upsert(library: StoredLibrary, draft: PastedSnippetDraft): StoredLibrary {
        val snippets = library.snippets.toMutableList()
        val index = snippets.indexOfFirst { sameID(it.id, draft.snippet.id) }
        if (index >= 0) snippets[index] = draft.snippet else snippets += draft.snippet
        val secrets = library.secretIDs.toMutableList()
        secrets.removeAll { sameID(it, draft.snippet.id) }
        if (draft.flaggedSecret) secrets += draft.snippet.id
        return library.copy(
            snippets = sortedSnippets(snippets),
            secretIDs = sortedIDs(secrets),
        )
    }

    fun deleteSnippet(library: StoredLibrary, id: String): StoredLibrary =
        library.copy(
            snippets = library.snippets.filterNot { sameID(it.id, id) },
            secretIDs = library.secretIDs.filterNot { sameID(it, id) },
        )

    fun upsertPack(library: StoredLibrary, pack: ContextPack): StoredLibrary {
        val packs = library.packs.toMutableList()
        val index = packs.indexOfFirst { sameID(it.id, pack.id) }
        if (index >= 0) packs[index] = pack else packs += pack
        return library.copy(packs = sortedPacks(packs))
    }

    fun deletePack(library: StoredLibrary, id: String): StoredLibrary =
        library.copy(packs = library.packs.filterNot { sameID(it.id, id) })

    fun matchingSnippets(library: StoredLibrary, query: String): List<Snippet> {
        val sorted = sortedSnippets(library.snippets)
        val needle = query.trim()
        if (needle.isEmpty()) return sorted
        return sorted.filter { snippet ->
            SnippetPreview.searchText(snippet, isFlagged(library, snippet.id)).contains(needle, ignoreCase = true)
        }
    }

    fun matchingPacks(library: StoredLibrary, query: String): List<ContextPack> {
        val sorted = sortedPacks(library.packs)
        val needle = query.trim()
        if (needle.isEmpty()) return sorted
        return sorted.filter { pack ->
            if (pack.title.contains(needle, ignoreCase = true) || pack.notes.contains(needle, ignoreCase = true)) {
                return@filter true
            }
            if (SnippetPreview.packShowsMask(pack)) return@filter false
            pack.items.any {
                it.title.contains(needle, ignoreCase = true) || it.body.contains(needle, ignoreCase = true)
            }
        }
    }
}

fun StoredLibrary.noteAppLaunch(now: String): StoredLibrary {
    var next = this
    if (next.firstLaunchAt == null) next = next.copy(firstLaunchAt = now)
    if (!next.didSeed) {
        next = next.copy(snippets = listOf(LibrarySeed.sample(now)), didSeed = true)
    }
    return next
}

fun StoredLibrary.recordInsert(): StoredLibrary = copy(successfulInsertCount = successfulInsertCount + 1)

fun StoredLibrary.nudgeIsEligible(now: Instant): Boolean {
    val start = firstLaunchAt?.let { runCatching { Instant.parse(it) }.getOrNull() }
    return TipJarNudge.isEligible(successfulInsertCount, start, now, tipNudgeDismissedForever)
}

object SnippetExchange {
    fun document(library: StoredLibrary): ExchangeDocument {
        val files = linkedMapOf<String, String>()
        for (snippet in library.snippets) {
            files[snippet.filename] = SnippetText.serializeMarkdown(snippet)
        }
        return ExchangeDocument(
            format = KeyboardPolicy.exchangeFormat,
            version = KeyboardPolicy.exchangeVersion,
            snippets = library.snippets,
            secretIDs = LibraryEditing.sortedIDs(library.secretIDs),
            packs = library.packs,
            markdownFiles = files,
        )
    }

    fun exportData(library: StoredLibrary): String = LibraryJson.json.encodeToString(document(library))

    fun merging(data: String, into: StoredLibrary, now: String = nowIso()): StoredLibrary {
        val trimmed = data.trim()
        if (trimmed.startsWith("---") && !trimmed.startsWith("{") && !trimmed.startsWith("[")) {
            return mergingMarkdown(trimmed, "imported.md", into, now)
        }
        val element = runCatching { LibraryJson.json.parseToJsonElement(trimmed) }.getOrNull()
            ?: if (!trimmed.startsWith("{") && !trimmed.startsWith("[")) {
                return mergingMarkdown(data, "imported.md", into, now)
            } else {
                throw ExchangeException("Unrecognized snippet file.")
            }
        when (element) {
            is JsonObject -> {
                if (element.containsKey("format")) {
                    val document = LibraryJson.json.decodeFromJsonElement(ExchangeDocument.serializer(), element)
                    if (document.format != KeyboardPolicy.exchangeFormat) {
                        throw ExchangeException("Unrecognized snippet file.")
                    }
                    if (document.version != KeyboardPolicy.exchangeVersion) {
                        throw ExchangeException("Unsupported snippet file version ${document.version}.")
                    }
                    return mergeDocument(document, into)
                }
                val snippet = runCatching {
                    LibraryJson.json.decodeFromJsonElement(Snippet.serializer(), element)
                }.getOrNull() ?: throw ExchangeException("Unrecognized snippet file.")
                return mergeDocument(
                    ExchangeDocument(KeyboardPolicy.exchangeFormat, KeyboardPolicy.exchangeVersion, snippets = listOf(snippet)),
                    into,
                )
            }
            is JsonArray -> {
                val snippets = LibraryJson.json.decodeFromJsonElement<List<Snippet>>(element)
                return mergeDocument(
                    ExchangeDocument(KeyboardPolicy.exchangeFormat, KeyboardPolicy.exchangeVersion, snippets = snippets),
                    into,
                )
            }
            else -> throw ExchangeException("Unrecognized snippet file.")
        }
    }

    fun mergingMarkdown(text: String, filename: String, into: StoredLibrary, now: String): StoredLibrary {
        val parsed = SnippetText.parseMarkdown(text, filename, now)
        val draft = PastedSnippetDraft(parsed, SnippetDrafting.shouldFlag(parsed.body, false))
        return LibraryEditing.upsert(into, draft)
    }

    private fun mergeDocument(document: ExchangeDocument, into: StoredLibrary): StoredLibrary {
        var copy = into
        val secret = document.secretIDs.map { it.uppercase() }.toMutableSet()
        for (snippet in document.snippets) {
            if (SnippetDrafting.shouldFlag(snippet.body, secret.contains(snippet.id.uppercase()))) {
                secret += snippet.id.uppercase()
            }
            copy = LibraryEditing.upsert(
                copy,
                PastedSnippetDraft(snippet, secret.contains(snippet.id.uppercase())),
            )
        }
        val knownIDs = document.snippets.map { it.id.uppercase() }.toSet()
        val knownNames = document.snippets.map { it.filename }.toSet()
        for ((filename, markdown) in document.markdownFiles.toSortedMap()) {
            val parsed = SnippetText.parseMarkdown(markdown, filename, parsedNow(document))
            if (parsed.id.uppercase() in knownIDs || filename in knownNames) continue
            copy = LibraryEditing.upsert(
                copy,
                PastedSnippetDraft(parsed, secret.contains(parsed.id.uppercase()) || SnippetDrafting.shouldFlag(parsed.body, false)),
            )
        }
        for (pack in document.packs) {
            copy = LibraryEditing.upsertPack(copy, pack)
        }
        return copy
    }

    private fun parsedNow(document: ExchangeDocument): String =
        document.snippets.firstOrNull()?.createdAt ?: nowIso()
}

object LibraryStore {
    fun encode(library: StoredLibrary): String {
        val normalized = library.copy(
            snippets = LibraryEditing.sortedSnippets(library.snippets),
            secretIDs = LibraryEditing.sortedIDs(library.secretIDs),
            packs = LibraryEditing.sortedPacks(library.packs),
        )
        return LibraryJson.json.encodeToString(normalized)
    }

    fun decode(text: String): StoredLibrary = runCatching {
        val element = LibraryJson.json.parseToJsonElement(text)
        val objectValue = element as? JsonObject ?: return@runCatching StoredLibrary()
        LibraryJson.json.decodeFromJsonElement(StoredLibrary.serializer(), migrateDismissedKey(objectValue))
    }.getOrElse { StoredLibrary() }

    private fun migrateDismissedKey(source: JsonObject): JsonObject {
        val legacyKey = "coffeeNudgeDismissedForever"
        if (!source.containsKey(legacyKey)) return source
        val legacy = source[legacyKey]?.jsonPrimitive?.booleanOrNull == true
        val current = source["tipNudgeDismissedForever"]?.jsonPrimitive?.booleanOrNull == true
        val content = source.toMutableMap()
        content.remove(legacyKey)
        content["tipNudgeDismissedForever"] = JsonPrimitive(legacy || current)
        return JsonObject(content)
    }
}

/** Fourteen 24-hour periods, matching `TipJarNudge.dayLength` on the Mac. */
fun fourteenDaysAfter(start: Instant): Instant = start.plus(14, ChronoUnit.DAYS)
